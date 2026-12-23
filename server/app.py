import os
import subprocess
import numpy as np
from scipy.fftpack import dct, idct
from pydub import AudioSegment
import zlib
from flask import Flask, request, jsonify, send_file, abort, make_response, send_from_directory
from flask_cors import CORS
from datetime import datetime
import traceback
from io import BytesIO
from mutagen.mp3 import MP3
from mutagen.id3 import ID3, ID3NoHeaderError, COMM
from mutagen.flac import FLAC
from mutagen.aiff import AIFF
from werkzeug.exceptions import HTTPException
from werkzeug.utils import safe_join, secure_filename
import json
import tempfile

app = Flask(__name__)
CORS(app)

UPLOAD_FOLDER = 'uploads'
WATERMARKED_FOLDER = 'watermarked'

# Création des dossiers s'ils n'existent pas
for folder in [UPLOAD_FOLDER, WATERMARKED_FOLDER]:
    if not os.path.exists(folder):
        os.makedirs(folder)

########################################
# Initialisation du modèle Sonics
########################################

# Chargé à la première analyse : le tatouage fonctionne sans PyTorch ni Sonics.
_detector = None


def get_detector():
    global _detector
    if _detector is None:
        import torch
        from sonics import HFAudioClassifier

        device = torch.device("cuda:0" if torch.cuda.is_available() else "cpu")
        model = HFAudioClassifier.from_pretrained("awsaf49/sonics-spectttra-alpha-120s")
        _detector = (model.to(device).eval(), device)
    return _detector


def stored_path(folder, *parts):
    """Chemin d'un fichier stocké, ou erreur 404 s'il sort du dossier prévu."""
    path = safe_join(folder, *parts)
    if path is None:
        abort(404)
    return path

# Fonction sigmoid pour normaliser les scores entre 0 et 1
def sigmoid(x):
    return 1 / (1 + np.exp(-x))

########################################
# Définitions des formats audio supportés
########################################

LOSSLESS_FORMATS = ["wav", "flac", "aiff"]
LOSSY_FORMATS = ["mp3", "aac", "ogg", "wma", "m4a", "opus"]
SUPPORTED_FORMATS = LOSSLESS_FORMATS + LOSSY_FORMATS

########################################
# Fonctions de conversion audio multi-format
########################################

def get_audio_format(filepath):
    """
    Détermine le format audio à partir du chemin du fichier.
    """
    ext = os.path.splitext(filepath)[1].lower().replace('.', '')
    return ext if ext else None

def is_lossless(fmt):
    """
    Vérifie si le format audio est sans perte.
    """
    return fmt in LOSSLESS_FORMATS

def audio_to_numpy(audio_source):
    """
    Lit un fichier audio (tous formats supportés) et retourne le signal audio 
    sous forme de tableau numpy (float32, normalisé) ainsi que le taux d'échantillonnage.
    """
    fmt = get_audio_format(audio_source)
    if fmt is None:
        raise ValueError("Format de fichier non supporté.")
    audio_seg = AudioSegment.from_file(audio_source, format=fmt)
    # Forcer l'audio en mono
    if audio_seg.channels > 1:
        audio_seg = audio_seg.set_channels(1)
    samples = np.array(audio_seg.get_array_of_samples()).astype(np.float32)
    samples /= 32768.0  # Normalisation pour audio 16 bits
    return samples, audio_seg.frame_rate, fmt

def numpy_to_audio(samples, sample_rate, output_path, fmt):
    """
    Convertit un tableau numpy en fichier audio au format spécifié.
    """
    samples = np.clip(samples, -1, 1)
    samples = np.clip(samples * 32768, -32768, 32767).astype(np.int16)  # Dénormalisation et conversion en int16
    audio_seg = AudioSegment(
        samples.tobytes(),
        frame_rate=sample_rate,
        sample_width=2,  # 16 bits = 2 octets
        channels=1
    )
    export_kwargs = {}
    if fmt in LOSSY_FORMATS:
        export_kwargs["bitrate"] = "320k"
    audio_seg.export(output_path, format=fmt, **export_kwargs)

def numpy_to_audio_bytes(samples, sample_rate, fmt):
    """
    Convertit un tableau numpy en bytes audio au format spécifié.
    Utilisé pour les tests d'insertion de watermark.
    """
    samples = np.clip(samples, -1, 1)
    samples = np.clip(samples * 32768, -32768, 32767).astype(np.int16)
    audio_seg = AudioSegment(
        samples.tobytes(),
        frame_rate=sample_rate,
        sample_width=2,
        channels=1
    )
    with tempfile.NamedTemporaryFile(suffix=f".{fmt}", delete=False) as tmpfile:
        tmp_path = tmpfile.name
    export_kwargs = {}
    if fmt in LOSSY_FORMATS:
        export_kwargs["bitrate"] = "320k"
    audio_seg.export(tmp_path, format=fmt, **export_kwargs)
    with open(tmp_path, "rb") as f:
        audio_bytes = f.read()
    os.remove(tmp_path)
    return audio_bytes

def audio_bytes_to_numpy(audio_bytes, fmt):
    """
    Convertit des bytes audio en tableau numpy.
    Utilisé pour les tests d'insertion de watermark.
    """
    with tempfile.NamedTemporaryFile(suffix=f".{fmt}", delete=False) as tmpfile:
        tmp_path = tmpfile.name
        tmpfile.write(audio_bytes)
    samples, sr, _ = audio_to_numpy(tmp_path)
    os.remove(tmp_path)
    return samples, sr

def get_mp3_info(filepath):
    """
    Extrait le débit et les métadonnées d'un fichier MP3.
    """
    audio_info = MP3(filepath)
    bitrate = audio_info.info.bitrate  
    bitrate_str = f"{bitrate // 1000}k"
    
    tags = {}
    if audio_info.tags:
        for key, value in audio_info.tags.items():
            tags[key] = str(value)
    return bitrate_str, tags

def ensure_file_size(input_path, output_path):
    """
    Vérifie que le fichier watermarqué est au moins de la même taille que le fichier d'origine.
    Si ce n'est pas le cas, ajoute un tag ID3 COMMENT contenant des données de padding.
    """
    original_size = os.path.getsize(input_path)
    watermarked_size = os.path.getsize(output_path)
    if watermarked_size < original_size:
        diff = original_size - watermarked_size
        print(f"Padding nécessaire : {diff} octets")
        fmt = get_audio_format(output_path)
        
        if fmt == "mp3":
            try:
                audio = ID3(output_path)
            except ID3NoHeaderError:
                audio = ID3()
            audio.delall("COMM")
            audio.add(COMM(encoding=3, lang='eng', desc='padding', text=" " * diff))
            audio.save(output_path)
        elif fmt == "flac":
            try:
                f = FLAC(output_path)
                f["WATERMARK_PADDING"] = "x" * diff
                f.save()
            except Exception:
                with open(output_path, "ab") as f:
                    f.write(b"\x00" * diff)
        elif fmt == "aiff":
            try:
                aiff = AIFF(output_path)
                aiff["comment"] = [" " * diff]
                aiff.save()
            except Exception:
                with open(output_path, "ab") as f:
                    f.write(b"\x00" * diff)
        elif fmt == "wav":
            with open(output_path, "ab") as f:
                f.write(b"\x00" * diff)
        else:
            print(f"Format {fmt} non pris en charge pour le padding, ignoring...")
            
        new_size = os.path.getsize(output_path)
        print(f"Taille après padding : {new_size} octets")
    else:
        print("Aucun padding nécessaire.")

########################################
# Fonctions d'insertion & extraction de watermark
########################################

def hamming_encode_bitblock(nibble):
    """
    Encode un bloc de 4 bits en utilisant Hamming(7,4).
    """
    if len(nibble) != 4:
        raise ValueError("La taille du bloc doit être égale à 4 bits")
    d1, d2, d3, d4 = nibble
    p1 = d1 ^ d2 ^ d4
    p2 = d1 ^ d3 ^ d4
    p3 = d2 ^ d3 ^ d4
    return [p1, p2, d1, p3, d2, d3, d4]

def hamming_decode_bitblock(block):
    """
    Décode un bloc de 7 bits encodé en Hamming(7,4)
    et renvoie les 4 bits de données.
    """
    if len(block) != 7:
        raise ValueError("La taille du bloc doit être égale à 7 bits")
    
    p1, p2, d1, p3, d2, d3, d4 = block
    c1 = p1 ^ d1 ^ d2 ^ d4
    c2 = p2 ^ d1 ^ d3 ^ d4
    c3 = p3 ^ d2 ^ d3 ^ d4
    syndrome = (c1 * 1) + (c2 * 2) + (c3 * 4)
    if syndrome > 0:
        if syndrome == 1:
            p1 = 1 - p1
        elif syndrome == 2:
            p2 = 1 - p2
        elif syndrome == 3:
            d1 = 1 - d1
        elif syndrome == 4:
            p3 = 1 - p3
        elif syndrome == 5:
            d2 = 1 - d2
        elif syndrome == 6:
            d3 = 1 - d3
        elif syndrome == 7:
            d4 = 1 - d4
    return [d1, d2, d3, d4]

def hamming_encode_bitstring(bit_list):
    """
    Encode une liste de bits en utilisant Hamming(7,4).
    """
    if len(bit_list) % 4 != 0:
        padding = 4 - (len(bit_list) % 4)
        bit_list.extend([0] * padding)
    encoded = []
    for i in range(0, len(bit_list), 4):
        nibble = bit_list[i:i+4]
        encoded.extend(hamming_encode_bitblock(nibble))
    return encoded

def hamming_decode_bitstring(encoded_bits):
    """
    Décode une liste de bits encodés en Hamming(7,4).
    """
    if len(encoded_bits) % 7 != 0:
        raise ValueError("La longueur des bits encodés doit être un multiple de 7")
    
    decoded = []
    for i in range(0, len(encoded_bits), 7):
        block = encoded_bits[i:i+7]
        if len(block) == 7:
            decoded.extend(hamming_decode_bitblock(block))
    return decoded

def get_coeff_indices(band_lower, band_upper, n, key):
    """
    Génère des indices de coefficients pseudo-aléatoires dans une bande de fréquence.
    """
    rng = np.random.RandomState(key)
    indices = rng.choice(np.arange(band_lower, band_upper), size=n, replace=False)
    return indices

def embed_watermark(audio, watermark, segment_length=2048, seed=42, modulation_strength=0.005, n_coeffs=5):
    """
    Insère un watermark dans le signal audio via la transformation DCT.
    Le watermark est encodé (avec CRC32) et corrigé par Hamming(7,4).
    Utilisation de plusieurs coefficients dans la bande de fréquence moyenne.
    """
    # Paramètres de bande de fréquence
    band_lower_pct = 33  # 33% du segment_length
    band_upper_pct = 66  # 66% du segment_length
    
    watermark_bytes = watermark.encode('utf-8')
    crc = zlib.crc32(watermark_bytes).to_bytes(4, 'big')
    watermark_with_crc = watermark_bytes + crc

    wm_bits = []
    for byte in watermark_with_crc:
        for i in range(7, -1, -1):
            wm_bits.append(1 if (byte >> i) & 1 else 0)
    
    encoded_bits = hamming_encode_bitstring(wm_bits)
    rep_length = len(encoded_bits)

    num_segments = len(audio) // segment_length
    # On s'assure d'utiliser uniquement des segments complets.
    audio = audio[:num_segments * segment_length]
    redundancy = num_segments // rep_length

    if redundancy < 1:
        # Watermark direct (sans CRC ni Hamming) si redondance impossible
        wm_bits = []
        for byte in watermark_bytes:
            for i in range(7, -1, -1):
                wm_bits.append(1 if (byte >> i) & 1 else 0)
        bits_needed = len(wm_bits)
        # Trouver automatiquement une longueur de segment adaptée
        segment_length = _auto_segment_length(len(audio), bits_needed)
        num_segments = len(audio) // segment_length
        if num_segments < bits_needed:
            raise ValueError("Le signal est trop court pour contenir le watermark, même sans correction d'erreur.")
        
        np.random.seed(seed)
        segment_indices = np.random.choice(np.arange(num_segments), size=bits_needed, replace=False)
        band_lower = int(segment_length * band_lower_pct / 100)
        band_upper = int(segment_length * band_upper_pct / 100)
        
        audio_watermarked = np.copy(audio)
        for bit_idx, (seg_idx, bit) in enumerate(zip(segment_indices, wm_bits)):
            start = seg_idx * segment_length
            end = start + segment_length
            segment = audio[start:end]
            segment = np.array(segment, dtype=np.float64)
            coeffs = dct(segment, norm='ortho')
            
            coeff_indices = get_coeff_indices(band_lower, band_upper, n_coeffs, bit_idx + seed)
            for idx in coeff_indices:
                coeffs[idx] += modulation_strength * (1 if bit == 1 else -1)
                
            audio_watermarked[start:end] = idct(coeffs, norm='ortho').astype(np.float32)
        return audio_watermarked
    else:
        print(f"Redondance calculée automatiquement : {redundancy}")
        watermark_bits_full = encoded_bits * redundancy
        watermark_mod = [1 if bit == 1 else -1 for bit in watermark_bits_full]

        if len(watermark_mod) > num_segments:
            raise ValueError("Le signal est trop court pour contenir le watermark avec la redondance calculée.")

        # Utiliser la seed pour le choix des segments
        np.random.seed(seed)
        segment_indices = np.random.choice(np.arange(num_segments), size=len(watermark_mod), replace=False)

        # Définir la bande de fréquence
        band_lower = int(segment_length * band_lower_pct / 100)
        band_upper = int(segment_length * band_upper_pct / 100)

        audio_watermarked = np.copy(audio)
        # Pour chaque segment, modifier plusieurs coefficients DCT dans la bande moyenne
        for bit_idx, (seg_idx, bit) in enumerate(zip(segment_indices, watermark_mod)):
            start = seg_idx * segment_length
            end = start + segment_length
            segment = audio[start:end]
            segment = np.array(segment, dtype=np.float64)  # Utiliser float64 pour plus de précision
            coeffs = dct(segment, norm='ortho')
            
            # Utiliser plusieurs coefficients pseudo-aléatoires
            coeff_indices = get_coeff_indices(band_lower, band_upper, n_coeffs, bit_idx + seed)
            for idx in coeff_indices:
                coeffs[idx] += modulation_strength * bit
                
            audio_watermarked[start:end] = idct(coeffs, norm='ortho').astype(np.float32)
        return audio_watermarked

def extract_watermark(audio, watermark_message_length, segment_length=2048, seed=42, modulation_strength=0.02, n_coeffs=5):
    """
    Extrait le watermark du signal audio en utilisant la bande de fréquence moyenne.
    Compatible avec la méthode d'insertion améliorée.
    """
    # Paramètres de bande de fréquence
    band_lower_pct = 33  # 33% du segment_length
    band_upper_pct = 66  # 66% du segment_length
    
    # Découper audio en segments entiers
    num_segments = len(audio) // segment_length
    audio = audio[:num_segments * segment_length]

    message_bytes_length = watermark_message_length + 4  # Message + CRC32
    bits_per_byte = 8
    total_data_bits = message_bytes_length * bits_per_byte

    hamming_blocks_needed = (total_data_bits + 3) // 4
    rep_length = hamming_blocks_needed * 7  # Longueur du bitstream Hamming
    redundancy = num_segments // rep_length

    if redundancy < 1:
        # Extraction directe (sans CRC ni Hamming) si redondance impossible
        bits_needed = watermark_message_length * 8
        segment_length = _auto_segment_length(len(audio), bits_needed)
        num_segments = len(audio) // segment_length
        if num_segments < bits_needed:
            raise ValueError("Le signal est trop court pour extraire le watermark.")
            
        np.random.seed(seed)
        segment_indices = np.random.choice(np.arange(num_segments), size=bits_needed, replace=False)
        band_lower = int(segment_length * band_lower_pct / 100)
        band_upper = int(segment_length * band_upper_pct / 100)
        
        bits = []
        for bit_idx, seg_idx in enumerate(segment_indices):
            start = seg_idx * segment_length
            end = start + segment_length
            segment = audio[start:end]
            segment = np.array(segment, dtype=np.float64)
            coeffs = dct(segment, norm='ortho')
            
            coeff_indices = get_coeff_indices(band_lower, band_upper, n_coeffs, bit_idx + seed)
            votes = [1 if coeffs[idx] >= 0 else -1 for idx in coeff_indices]
            bits.append(1 if np.sum(votes) >= 0 else 0)
            
        bytes_array = []
        for i in range(0, len(bits), 8):
            byte_bits = bits[i:i+8]
            if len(byte_bits) < 8:
                break
            byte_val = 0
            for bit in byte_bits:
                byte_val = (byte_val << 1) | bit
            bytes_array.append(byte_val)
        watermark_bytes = bytes(bytes_array)
        
        try:
            watermark_str = watermark_bytes.decode('utf-8', errors='replace')
        except UnicodeDecodeError:
            watermark_str = "Erreur de décodage (UTF-8, court)"
        return watermark_str
    else:
        print(f"Redondance calculée automatiquement : {redundancy}")
        total_bits = redundancy * rep_length

        # Utiliser la seed pour le choix des segments
        np.random.seed(seed)
        segment_indices = np.random.choice(np.arange(num_segments), size=total_bits, replace=False)

        # Définir la bande de fréquence
        band_lower = int(segment_length * band_lower_pct / 100)
        band_upper = int(segment_length * band_upper_pct / 100)

        extracted_bits = []
        for bit_idx, seg_idx in enumerate(segment_indices):
            start = seg_idx * segment_length
            end = start + segment_length
            segment = audio[start:end]
            segment = np.array(segment, dtype=np.float64)  # Utiliser float64 pour plus de précision
            coeffs = dct(segment, norm='ortho')
            
            # Extrait plusieurs coefficients pour un vote majoritaire
            coeff_indices = get_coeff_indices(band_lower, band_upper, n_coeffs, bit_idx + seed)
            votes = [1 if coeffs[idx] >= 0 else -1 for idx in coeff_indices]
            extracted_bits.append(1 if np.sum(votes) >= 0 else 0)
    
        # Reshape pour voter entre les redondances
        arr = np.array(extracted_bits).reshape((redundancy, rep_length))
        final_bits = []
        for col in range(rep_length):
            final_bits.append(1 if np.sum(arr[:, col]) >= (redundancy / 2.0) else 0)
        
        # Décodage Hamming
        decoded_bits = hamming_decode_bitstring(final_bits)
        decoded_bits = decoded_bits[:total_data_bits]
        
        # Reconstruction en bytes
        bytes_array = []
        for i in range(0, len(decoded_bits), 8):
            byte_bits = decoded_bits[i:i+8]
            if len(byte_bits) < 8:
                break
            byte_val = 0
            for bit in byte_bits:
                byte_val = (byte_val << 1) | bit
            bytes_array.append(byte_val)
        watermark_bytes = bytes(bytes_array)

        if len(watermark_bytes) < 4:
            raise ValueError("Watermark décodé trop court.")
        message = watermark_bytes[:-4]
        crc_extracted = watermark_bytes[-4:]
        crc_calculated = zlib.crc32(message).to_bytes(4, 'big')
        
        if crc_extracted != crc_calculated:
            print("Avertissement : Le CRC ne correspond pas, le watermark extrait pourrait être erroné.")
        else:
            print("CRC vérifié avec succès.")
        
        try:
            watermark_str = message.decode('utf-8')
        except UnicodeDecodeError:
            watermark_str = "Erreur de décodage (UTF-8)"
        
        return watermark_str

def _auto_segment_length(audio_len, bits_needed):
    """
    Détermine automatiquement la longueur de segment optimale en fonction de la taille
    du signal audio et du nombre de bits nécessaires.
    """
    for seglen in [512, 1024, 2048, 4096, 8192, 16384]:
        if (audio_len // seglen) >= bits_needed:
            return seglen
    # Si vraiment trop court, prend le max possible
    return max(128, audio_len // bits_needed)

def embed_watermark_with_test(audio, watermark, segment_length=2048, seed=42, initial_modulation_strength=0.005, n_coeffs=5):
    """
    Insère le watermark dans l'audio et teste localement l'extraction.
    Augmente progressivement le facteur de modulation jusqu'à succès ou limite maximale.
    """
    max_modulation = 0.5
    modulation_step = 0.005
    current_modulation = initial_modulation_strength
    
    # S'assurer que le watermark est exactement sur 104 caractères
    watermark_fixed = watermark.ljust(104)[:104]
    
    # Déterminer le format en fonction du type d'audio
    sample_rate = 44100
    fmt = "wav"  # Format par défaut pour les tests
    
    if isinstance(audio, tuple) and len(audio) >= 2:
        sample_rate = audio[1]
        audio = audio[0]
    
    while current_modulation <= max_modulation:
        print(f"Tentative avec modulation_strength = {current_modulation}")
        watermarked_audio = embed_watermark(
            audio, watermark_fixed, segment_length, seed, current_modulation, n_coeffs
        )
        
        # Test avec conversion en format audio pour simuler les pertes
        audio_bytes = numpy_to_audio_bytes(watermarked_audio, sample_rate, fmt)
        test_audio, _ = audio_bytes_to_numpy(audio_bytes, fmt)
        
        try:
            extracted = extract_watermark(
                test_audio, len(watermark_fixed), segment_length, seed, current_modulation, n_coeffs
            )
        except Exception as e:
            print(f"Erreur lors de l'extraction de test: {e}")
            extracted = ""
            
        if extracted.strip() == watermark_fixed.strip():
            print(f"Watermark inséré avec succès avec modulation_strength = {current_modulation}")
            return watermarked_audio, current_modulation
        else:
            print(f"Échec avec modulation_strength = {current_modulation}, augmentation de {modulation_step}")
            current_modulation += modulation_step
            
    raise ValueError(f"Impossible d'insérer correctement le watermark avec modulation_strength <= {max_modulation}")

########################################
# Endpoint Deepfake avec Sonics
########################################

def predict_deepfake(filepath):
    try:
        import librosa
        import torch

        sonics_model, device = get_detector()
        
        # Charger l'audio avec librosa
        waveform, sr = librosa.load(filepath, sr=None, mono=True)
        
        # Rééchantillonner à 16kHz si nécessaire (fréquence attendue par Sonics)
        target_sr = 16000
        if sr != target_sr:
            print(f"Rééchantillonnage de {sr}Hz à {target_sr}Hz...")
            waveform = librosa.resample(waveform, orig_sr=sr, target_sr=target_sr)
        
        # Convertir en tenseur PyTorch
        audio_tensor = torch.tensor(waveform).float().to(device)
        
        # Ajouter dimension de batch si nécessaire
        if audio_tensor.dim() == 1:
            audio_tensor = audio_tensor.unsqueeze(0)
        
        # Inférence
        with torch.no_grad():
            outputs = sonics_model.forward(audio_tensor)
            
            # Traitement du score
            if isinstance(outputs, torch.Tensor):
                score = outputs.item() if outputs.numel() == 1 else outputs[0][0].item()
                
                # Normalisation et interprétation du score
                if score > 0:  # Score positif peut indiquer deepfake
                    fake_score = sigmoid(score)
                    real_score = 1 - fake_score
                else:  # Score négatif peut indiquer authentique
                    real_score = sigmoid(-score)
                    fake_score = 1 - real_score
                
                print(f"Score brut: {score:.4f}")
                print(f"Score 'réel': {real_score:.4f}")
                print(f"Score 'deepfake': {fake_score:.4f}")
                
                # Déterminer la prédiction finale
                if real_score > fake_score:
                    prediction = "REAL"
                else:
                    prediction = "FAKE"
                
                print(f"Prédiction: {prediction}")
                
                # Renvoyer le résultat dans le format attendu par l'API
                return f"{prediction}|{fake_score if prediction == 'FAKE' else real_score}"
            else:
                print("Format de sortie inattendu:", type(outputs))
                return "UNKNOWN|0.5"
    except Exception as e:
        print("Erreur lors de l'analyse de deepfake avec Sonics:", e)
        traceback.print_exc()
        return "ERROR|0.5"

def process_deepfake_verification(file, uid):
    try:
        timestamp = datetime.now().strftime("%Y%m%d%H%M%S")
        new_filename = secure_filename(f"{uid}_{timestamp}_{file.filename}")
        filepath = os.path.join(UPLOAD_FOLDER, new_filename)
        print(f"Enregistrement du fichier audio sous : {filepath}")
        file.save(filepath)
        return new_filename
    except Exception as e:
        print("Erreur dans process_deepfake_verification :", e)
        raise e

########################################
# Endpoints Flask
########################################

@app.route('/upload', methods=['POST'])
def upload_file():
    try:
        if 'audio' not in request.files:
            return jsonify({"error": "Aucun fichier fourni"}), 400
        file = request.files['audio']
        if file.filename == '':
            return jsonify({"error": "Aucun fichier sélectionné"}), 400

        uid = request.form.get('uid')
        if not uid:
            return jsonify({"error": "Identifiant utilisateur manquant"}), 400

        new_filename = process_deepfake_verification(file, uid)
        return jsonify({
            "message": "Fichier uploadé avec succès",
            "filename": new_filename
        }), 200
    except HTTPException:
        raise
    except Exception as e:
        print("Erreur dans /upload :", e)
        traceback.print_exc()
        return jsonify({
            "error": "Erreur interne du serveur"
        }), 500

@app.route('/analyze', methods=['POST'])
def analyze_file():
    try:
        data = request.get_json()
        if not data or 'filename' not in data:
            return jsonify({"error": "Nom de fichier manquant"}), 400
        
        filename = data['filename']
        filepath = stored_path(UPLOAD_FOLDER, filename)
        if not os.path.exists(filepath):
            print(f"Erreur : fichier introuvable : {filepath}")
            return jsonify({"error": f"Fichier introuvable: {filename}"}), 404

        detection_result = predict_deepfake(filepath)
        word, number = detection_result.split('|')
        percentage = round(float(number) * 1000) / 1000.0
        
        return jsonify({
            "filename": filename,
            "result": word,
            "score": percentage,
        }), 200
    except HTTPException:
        raise
    except Exception as e:
        print("Erreur dans /analyze :", e)
        traceback.print_exc()
        return jsonify({
            "error": "Erreur interne du serveur"
        }), 500

@app.route('/watermark', methods=['POST'])
def watermark_file():
    try:
        data = request.get_json()
        if not data or 'filename' not in data:
            return jsonify({"error": "Nom de fichier manquant"}), 400
        
        filename = data['filename']
        watermark_text = data.get("watermark_text", "")
        watermark_text = watermark_text.ljust(104)[:104]
        
        input_path = stored_path(UPLOAD_FOLDER, filename)
        if not os.path.exists(input_path):
            return jsonify({"error": f"Fichier introuvable: {filename}"}), 404

        # Utilisation de la nouvelle fonction multiformat pour charger l'audio
        audio, sample_rate, fmt_in = audio_to_numpy(input_path)
        
        # Conservation des métadonnées pour les formats qui les supportent
        tags = None
        bitrate_str = "320k"  # Valeur par défaut
        if fmt_in == "mp3":
            bitrate_str, tags = get_mp3_info(input_path)
        
        # Utilisation de la nouvelle fonction d'insertion de watermark avec test automatique
        initial_modulation = 0.02  # Valeur de départ
        n_coeffs = 5  # Nombre de coefficients à modifier par bit
        watermarked_audio, actual_modulation = embed_watermark_with_test(
            audio, watermark_text, segment_length=2048, seed=42, 
            initial_modulation_strength=initial_modulation, n_coeffs=n_coeffs
        )
        
        print(f"Watermark inséré avec modulation_strength optimisé à {actual_modulation}")
        
        # Construction du nom du dossier et du fichier de sortie
        folder_name = filename[:44].strip()
        MAX_FOLDER_NAME_LENGTH = 50
        folder_name = folder_name[:MAX_FOLDER_NAME_LENGTH].strip()
        output_subfolder = os.path.join(WATERMARKED_FOLDER, folder_name)
        os.makedirs(output_subfolder, exist_ok=True)
        
        new_filename = os.path.basename(filename)
        if len(new_filename) > 44:
            new_filename = new_filename[44:]
        
        MAX_FILE_NAME_LENGTH = 50
        name_only, ext = os.path.splitext(new_filename)
        name_only = name_only[:MAX_FILE_NAME_LENGTH].strip()
        
        # Préserver l'extension du fichier d'origine
        if not ext or ext == "":
            ext = f".{fmt_in}"
        
        new_filename = name_only + ext
        
        timestamp = datetime.now().strftime("%H%M%S")
        temp_output_path = os.path.join(output_subfolder, f"temp_{timestamp}_{new_filename}")
        final_output_path = os.path.join(output_subfolder, new_filename)
        
        # Utilisation du format d'origine pour l'export
        fmt_out = fmt_in if fmt_in else get_audio_format(final_output_path)
        if not fmt_out:
            fmt_out = "mp3"  # Format par défaut
            
        # Sauvegarde de l'audio watermarqué
        if fmt_out == "mp3":
            numpy_to_audio(watermarked_audio, sample_rate, temp_output_path, fmt_out)
        else:
            numpy_to_audio(watermarked_audio, sample_rate, temp_output_path, fmt_out)
        
        # Sauvegarde des métadonnées pour référence
        metadata_json_path = os.path.join(output_subfolder, f"metadata_{timestamp}.json")
        with open(metadata_json_path, 'w', encoding='utf-8') as f:
            json_tags = {}
            if tags:
                for key, value in tags.items():
                    json_tags[key] = str(value)
            json.dump(json_tags, f, ensure_ascii=False, indent=2)
        
        # Gestion des métadonnées et du remuxage pour les formats qui le supportent
        if fmt_out == "mp3":
            audio_only_cmd = [
                'ffmpeg', '-y',
                '-i', temp_output_path,
                '-i', input_path,
                '-map', '0:a',
                '-map', '1:v?',
                '-c:a', 'copy',
                '-c:v', 'copy',
                final_output_path
            ]
            
            try:
                subprocess.run(audio_only_cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                
                # Application des métadonnées avec ffmpeg
                ffmetadata_path = os.path.join(output_subfolder, f"ffmetadata_{timestamp}.txt")
                with open(ffmetadata_path, 'w', encoding='utf-8') as f:
                    f.write(";FFMETADATA1\n")
                    if tags:
                        for key, value in tags.items():
                            if key.lower() not in ['cover', 'picture', 'artwork', 'image']:
                                safe_value = str(value).replace('\n', '\\n').replace('=', '\\=').replace(';', '\\;')
                                f.write(f"{key}={safe_value}\n")
                
                metadata_cmd = [
                    'ffmpeg', '-y',
                    '-i', final_output_path,
                    '-i', ffmetadata_path,
                    '-map_metadata', '1',
                    '-codec', 'copy',
                    '-id3v2_version', '3',
                    f"{final_output_path}.with_metadata.mp3"
                ]
                
                try:
                    subprocess.run(metadata_cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                    os.remove(final_output_path)
                    os.rename(f"{final_output_path}.with_metadata.mp3", final_output_path)
                except subprocess.CalledProcessError:
                    print("Avertissement: Impossible d'appliquer toutes les métadonnées, mais le fichier audio est correctement watermarqué")
                os.remove(ffmetadata_path)
            except subprocess.CalledProcessError as e:
                print(f"Erreur lors du remuxage: {e}")
                print(f"Sortie stderr: {e.stderr.decode() if e.stderr else 'Non disponible'}")
                os.rename(temp_output_path, final_output_path)
        else:
            # Pour les autres formats, renommer simplement le fichier temporaire
            os.rename(temp_output_path, final_output_path)
        
        # Nettoyage des fichiers temporaires
        if os.path.exists(temp_output_path):
            os.remove(temp_output_path)
        if os.path.exists(metadata_json_path):
            os.remove(metadata_json_path)
            
        # Assurer la taille du fichier (pour éviter les détections de modification)
        ensure_file_size(input_path, final_output_path)
        
        return jsonify({
            "message": "Watermark inséré avec succès",
            "original_file": filename,
            "watermarked_file": new_filename,
            "watermarked_folder": folder_name,
            "watermark_text": watermark_text,
            "modulation_strength": actual_modulation
        }), 200
    except HTTPException:
        raise
    except Exception as e:
        print("Erreur dans /watermark:", e)
        traceback.print_exc()
        return jsonify({
            "error": "Erreur interne du serveur"
        }), 500

@app.route('/extract_watermark', methods=['POST'])
def extract_watermark_endpoint():
    try:
        data = request.get_json()
        if not data or 'filename' not in data:
            return jsonify({"error": "Nom de fichier manquant"}), 400

        filename = data['filename']
        watermark_message_length = int(data.get('watermark_message_length', 104))
        segment_length = int(data.get('segment_length', 2048))
        seed = int(data.get('seed', 42))
        modulation_strength = float(data.get('modulation_strength', 0.2))
        auto_modulation = data.get('auto_modulation', False)
        n_coeffs = int(data.get('n_coeffs', 5))

        input_path = stored_path(UPLOAD_FOLDER, filename)
        if not os.path.exists(input_path):
            return jsonify({"error": f"Fichier introuvable: {filename}"}), 404

        # Utilisation de la nouvelle fonction multiformat
        audio, _, _ = audio_to_numpy(input_path)
        
        if auto_modulation:
            modulation_values = [0.005 + i*0.005 for i in range(100)]
            for mod_value in modulation_values:
                try:
                    extracted = extract_watermark(
                        audio, watermark_message_length, 
                        segment_length, seed, mod_value, n_coeffs
                    )
                    if any(c.isalnum() for c in extracted):
                        watermark_text = extracted
                        used_modulation = mod_value
                        break
                except Exception as e:
                    continue
            else:
                return jsonify({
                    "error": "Impossible d'extraire un watermark valide avec les paramètres fournis"
                }), 404
        else:
            watermark_text = extract_watermark(
                audio, watermark_message_length, 
                segment_length, seed, modulation_strength, n_coeffs
            )
            used_modulation = modulation_strength
            
        print("Watermark extrait :", watermark_text)
        
        return jsonify({
            "message": "Watermark extrait avec succès",
            "watermark": watermark_text,
            "modulation_used": used_modulation
        }), 200
    except HTTPException:
        raise
    except Exception as e:
        traceback.print_exc()
        return jsonify({
            "error": "Erreur interne du serveur"
        }), 500

@app.route('/download/<path:folder>/<filename>', methods=['GET'])
def download_file(folder, filename):
    safe_filename = secure_filename(filename)
    try:
        if os.path.exists(stored_path(WATERMARKED_FOLDER, folder, safe_filename)):
            return send_from_directory(os.path.abspath(stored_path(WATERMARKED_FOLDER, folder)), safe_filename, as_attachment=True)
        elif os.path.exists(os.path.join(UPLOAD_FOLDER, safe_filename)):
            return send_from_directory(os.path.abspath(UPLOAD_FOLDER), safe_filename, as_attachment=True)
        else:
            return jsonify({"error": f"Fichier {safe_filename} introuvable"}), 404
    except HTTPException:
        raise
    except Exception as e:
        return jsonify({"error": f"Erreur lors du téléchargement: {str(e)}"}), 500

########################################
# Gestionnaire global d'erreurs
########################################

@app.errorhandler(Exception)
def handle_exception(e):
    if isinstance(e, HTTPException):
        return jsonify({"error": e.description}), e.code
    print("Unhandled Exception:", e)
    traceback.print_exc()
    return jsonify({
        "error": "Erreur interne du serveur"
    }), 500

if __name__ == '__main__':
    app.run(host=os.environ.get('HOST', '127.0.0.1'), port=5000)
// ignore_for_file: unused_import, depend_on_referenced_packages, library_private_types_in_public_api, use_build_context_synchronously, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../services/server_service.dart';
import 'audio_info_control_card.dart';

class AudioScreen extends StatefulWidget {
  const AudioScreen({super.key});
  @override
  _AudioScreenState createState() => _AudioScreenState();
}

class _AudioScreenState extends State<AudioScreen>
    with SingleTickerProviderStateMixin {
  PlatformFile? _selectedFile;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  String _uploadStatus = '';
  double _uploadProgress = 0.0;
  bool _uploadSuccessful = false;
  bool _isUploading = false; // Nouvel état pour suivre le téléversement
  String _uploadedFilename = '';
  late AnimationController _animationController;

  final GlobalKey _uploadProgressKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _audioPlayer.onDurationChanged
        .listen((duration) => setState(() => _duration = duration));
    _audioPlayer.onPositionChanged
        .listen((position) => setState(() => _position = position));
    _audioPlayer.onPlayerComplete.listen((event) => setState(() {
          _isPlaying = false;
          _position = Duration.zero;
          _animationController.stop();
        }));
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _selectAudio() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'mp3',
        'wav',
        'm4a',
        'aac',
        'flac',
        'ogg',
        'wma',
        'mp4',
        'mov',
        'avi',
        'mkv',
        'wmv',
        'flv'
      ],
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() {
        _selectedFile = result.files.first;
        _position = _duration = Duration.zero;
        _uploadStatus = '';
        _uploadProgress = 0.0;
        _uploadSuccessful = false;
        _isUploading = false; // Reset de l'état d'upload
        _uploadedFilename = '';
      });
      _audioPlayer.stop();
      _isPlaying = false;
      _animationController.stop();
    }
  }

  Future<void> _uploadAudioFile() async {
    if (_selectedFile == null || _selectedFile!.path == null) {
      setState(() => _uploadStatus = 'Aucun fichier sélectionné.');
      return;
    }

    String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _uploadStatus = 'Utilisateur non connecté.');
      return;
    }

    File file = File(_selectedFile!.path!);
    final int fileLength = await file.length();
    String serverUrl =
        Provider.of<ServerService>(context, listen: false).serverUrl;
    var uri = Uri.parse('$serverUrl/upload');
    var request = http.MultipartRequest('POST', uri);
    request.fields['uid'] = uid;

    final stream = file.openRead();
    final progressStream = _ProgressByteStream(
      stream,
      fileLength,
      (progress) => setState(() => _uploadProgress = progress),
    );

    request.files.add(http.MultipartFile(
      'audio',
      progressStream,
      fileLength,
      filename: p.basename(file.path),
    ));

    setState(() {
      _uploadProgress = 0.0;
      _uploadStatus = "Envoi en cours...";
      _isUploading = true; // Début du téléversement
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_uploadProgressKey.currentContext != null) {
        Scrollable.ensureVisible(
          _uploadProgressKey.currentContext!,
          duration: const Duration(milliseconds: 500),
        );
      }
    });

    try {
      final response = await request.send();
      if (response.statusCode == 200) {
        final resBody = await http.Response.fromStream(response);
        final Map<String, dynamic> data = jsonDecode(resBody.body);
        setState(() {
          _uploadStatus = 'Fichier envoyé avec succès !';
          _uploadSuccessful = true;
          _isUploading = false; // Fin du téléversement
          _uploadedFilename = data['filename'] ?? '';
        });
      } else {
        setState(() {
          _uploadStatus =
              'Erreur lors de l\'envoi du fichier : ${response.statusCode}';
          _uploadSuccessful = false;
          _isUploading = false; // Fin du téléversement en erreur
        });
      }
    } catch (e) {
      setState(() {
        _uploadStatus = 'Erreur lors de l\'envoi du fichier : $e';
        _uploadSuccessful = false;
        _isUploading = false; // Fin du téléversement en erreur
      });
    }
  }

  void _navigateToInsertWatermark() {
    Navigator.pushNamed(context, '/analysis', arguments: _uploadedFilename);
  }

  void _navigateToCheckWatermark() {
    Navigator.pushNamed(context, '/recupererW', arguments: _uploadedFilename);
  }

  Widget _buildUploadProgress() {
    // N'afficher que si on est en train de téléverser
    if (!_isUploading) return const SizedBox();

    return Container(
      key: _uploadProgressKey,
      width: MediaQuery.of(context).size.width * 0.9,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Téléversement en cours...",
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontWeight: FontWeight.w500,
                  )),
              Text("${(_uploadProgress * 100).toStringAsFixed(0)}%",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  )),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: _uploadProgress,
            backgroundColor: Colors.white.withOpacity(0.15),
            valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade200),
            borderRadius: BorderRadius.circular(10),
            minHeight: 8,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusMessage() {
    if (_uploadStatus.isEmpty || _isUploading) return const SizedBox();

    Color statusColor = Colors.white.withOpacity(0.8);
    IconData statusIcon = Icons.info_outline;

    if (_uploadStatus.contains('succès')) {
      statusColor = Colors.green.shade300;
      statusIcon = Icons.check_circle_outline;
    } else if (_uploadStatus.contains('Erreur')) {
      statusColor = Colors.red.shade300;
      statusIcon = Icons.error_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(statusIcon, color: statusColor),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_uploadStatus,
                  style: TextStyle(
                      color: statusColor, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool isPrimary = true,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        foregroundColor: isPrimary ? Colors.blue.shade800 : Colors.white,
        backgroundColor: isPrimary ? Colors.white : Colors.blue.shade800,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isPrimary
              ? BorderSide.none
              : BorderSide(color: Colors.white.withOpacity(0.3)),
        ),
        elevation: isPrimary ? 8 : 0,
        shadowColor:
            isPrimary ? Colors.black.withOpacity(0.3) : Colors.transparent,
        minimumSize: Size(MediaQuery.of(context).size.width * 0.85, 58),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24),
          const SizedBox(width: 12),
          Text(label,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5)),
        ],
      ),
    );
  }

  Widget _buildWatermarkButtons() {
    return Column(
      children: [
        _buildPrimaryButton(
          label: "Insérer un watermark",
          icon: Icons.copyright_outlined,
          onPressed: _navigateToInsertWatermark,
        ),
        const SizedBox(height: 12),
        _buildPrimaryButton(
          label: "Vérifier un watermark",
          icon: Icons.verified_outlined,
          onPressed: _navigateToCheckWatermark,
          isPrimary: true,
        ),
        const SizedBox(height: 12),
        _buildPrimaryButton(
          label: "Sélectionner un autre fichier",
          icon: Icons.file_upload_outlined,
          onPressed: _selectAudio,
          isPrimary: false,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isFileSelected = _selectedFile != null;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade900,
              Colors.indigo.shade800,
              Colors.purple.shade900
            ],
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new,
                          color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Expanded(
                        child: Text(
                      "Audio Studio",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5),
                    )),
                    IconButton(
                      icon: const Icon(Icons.help_outline, color: Colors.white),
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        if (isFileSelected) ...[
                          AudioInfoControlCard(
                            file: _selectedFile,
                            isPlaying: _isPlaying,
                            position: _position,
                            duration: _duration,
                            onTogglePlay: () async {
                              if (_selectedFile != null &&
                                  _selectedFile!.path != null) {
                                if (_isPlaying) {
                                  await _audioPlayer.pause();
                                  _animationController.stop();
                                  setState(() => _isPlaying = false);
                                } else {
                                  await _audioPlayer.play(
                                      DeviceFileSource(_selectedFile!.path!));
                                  _animationController.repeat(reverse: true);
                                  setState(() => _isPlaying = true);
                                }
                              }
                            },
                            onSliderChanged: (value) async {
                              await _audioPlayer
                                  .seek(Duration(seconds: value.toInt()));
                            },
                            animationController: _animationController,
                          ),
                          const SizedBox(height: 24),
                          _buildUploadProgress(),
                          if (_uploadStatus.isNotEmpty && !_isUploading) ...[
                            const SizedBox(height: 16),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              child: _buildStatusMessage(),
                            ),
                          ],
                          const SizedBox(height: 24),
                        ] else ...[
                          SizedBox(
                            height: 200,
                            child: Center(
                              child: Icon(
                                Icons.audio_file_outlined,
                                size: 120,
                                color: Colors.white.withOpacity(0.3),
                              ),
                            ),
                          ),
                          const Text("Sélectionnez un fichier audio",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500)),
                          const SizedBox(height: 16),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 40),
                            child: Text(
                              "Tous les formats audio et vidéo sont supportés et conservés dans leur format d'origine",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 14),
                            ),
                          ),
                          const SizedBox(height: 40),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  border: Border(
                      top: BorderSide(
                          color: Colors.white.withOpacity(0.1), width: 1)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    )
                  ],
                ),
                child: Column(
                  children: [
                    if (isFileSelected) ...[
                      if (_uploadSuccessful) ...[
                        _buildWatermarkButtons(),
                      ] else ...[
                        _buildPrimaryButton(
                          label: "Envoyer l'audio au serveur",
                          icon: Icons.cloud_upload_outlined,
                          onPressed: _isUploading
                              ? null
                              : _uploadAudioFile, // Désactiver pendant l'upload
                        ),
                        const SizedBox(height: 12),
                        _buildPrimaryButton(
                          label: "Sélectionner un autre fichier",
                          icon: Icons.file_upload_outlined,
                          onPressed: _isUploading
                              ? null
                              : _selectAudio, // Désactiver pendant l'upload
                          isPrimary: false,
                        ),
                      ],
                    ] else ...[
                      _buildPrimaryButton(
                        label: "Sélectionner un fichier média",
                        icon: Icons.file_upload_outlined,
                        onPressed: _selectAudio,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressByteStream extends Stream<List<int>> {
  final Stream<List<int>> _stream;
  final int totalBytes;
  final void Function(double) onProgress;
  int _bytesSent = 0;

  _ProgressByteStream(this._stream, this.totalBytes, this.onProgress);

  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    return _stream.listen(
      (data) {
        _bytesSent += data.length;
        onProgress(_bytesSent / totalBytes);
        if (onData != null) onData(data);
      },
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

# Audio authenticity app

Mobile app that checks whether a recording is synthetic, hides an inaudible watermark in it, and records a proof of origin on a blockchain. This is my final-year project at Smart Tunisian Technoparks (S2T), for my bachelor's degree at ISET'Com (2025).

![Dashboard, file details and synthetic audio check](docs/1_overview.png)

## How it works

1. **Detect.** The server screens the file with SONICS, a pretrained model for AI-generated songs.
2. **Mark.** Author and date are hidden in the sound with a discrete cosine transform (DCT). They can be read back without the original file.
3. **Record.** A SHA-256 hash is stored by a smart contract on Ethereum Sepolia, a test network.
4. **Verify.** The app reads the watermark, computes the hash again and compares it with the one on the blockchain.

![Adding a watermark and recording its hash](docs/2_protect.png)
![Checking a recording](docs/3_verify.png)

The watermarking method and its results on 200 files are in [audio-watermarking](https://github.com/amen-hadded/audio-watermarking).

## Repository

| Folder | Content |
|---|---|
| `lib/` | Flutter app: accounts, import, analysis, watermarking, blockchain, verification |
| `server/` | Flask server: detection, watermarking, extraction |
| `contracts/` | Solidity contract |

The source of the contract deployed in 2025 was lost. `DataStorage.sol` is rewritten from its interface, which it matches exactly, but it has not been deployed.

## Run it

**Server.** You need Python 3.10+ and [ffmpeg](https://ffmpeg.org/).

```bash
cd server
pip install -r requirements.txt
pip install -r requirements-detection.txt   # only for synthetic audio detection
python app.py
```

To use a real phone, start it with `HOST=0.0.0.0` on a trusted network: the server has no access control.

**App.** You need Flutter, a Firebase project with e-mail sign-in, and a Sepolia RPC address.

```bash
flutterfire configure
cp config.example.json config.json          # then fill it in
flutter run --dart-define-from-file=config.json
```

The wallet phrase ends up inside the built app, where it can be extracted. Use a wallet made only for tests, with no real funds.

## Tests

```bash
flutter test
cd server && pip install pytest && pytest
```

Sign-in, detection and blockchain transactions need outside services and are not covered. This version, without its keys, has not been run on a phone yet.

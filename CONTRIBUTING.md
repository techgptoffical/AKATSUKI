# Contributing

Thank you for helping.

**Reporting a fault:** use the form under *Issues*. Never paste an API key or a private conversation.

**Changing code**
1. Fork the repository and make a branch.
2. Run `bash tools/test.sh`. It needs no key, no account and no window. [ARCHITECTURE.md](docs/ARCHITECTURE.md) shows where things are, [DESIGN.md](docs/DESIGN.md) holds the rules of the interface.
3. Open a pull request that says what changed, why, and how you tried it. The same tests run there.

**Texts and translations:** every text of the interface stands in `tools/lang/*.txt` as `English | Hindi | Hinglish`. Run `python tools/lang.py` afterwards; it reports missing or damaged lines.

**Please do not add**
- pictures, names or sounds you have no rights to, including characters from anime, films or games
- anything that costs money without a clear question first
- anything that goes around a service's limits
- features that act on the PC without asking

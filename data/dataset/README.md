# The contest's data

The 17 CSV files of the contest's dataset (4.6 MB) are not kept in this repository. The image build downloads them
from the organisers' setup repository at a fixed commit,
[isc-chlangle/sc-developer-contest-setup at 90f15b9](https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset),
and uses a file only when its SHA-256 matches its line in `SHA256SUMS`, which lists all 17.

To put them here yourself, from the repository's root, with Python 3 and no other package:

    python3 -I python/contrast_dataset/fetch.py data/dataset --route hand

With no internet access from this machine, download the 17 files from the link above into this folder by hand. Files
placed here are used when they match `SHA256SUMS`, and nothing is downloaded for them.

The data is the organisers' work, published under the MIT licence, Copyright (c) 2026 InterSystems Corporation. Its
notice is in `LICENSE` beside this file, copied byte for byte from that commit, and travels with every copy of the data.

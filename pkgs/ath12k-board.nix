# linux-firmware's WCN7850 board-2.bin has no entry for this board, so Wi-Fi fails with
# "failed to fetch board data". The port's script clones the generic (T14s) entry under
# this board's name. Built locally: the modified file may not be redistributed.
{
  runCommand,
  python3,
  zstd,
  linux-firmware,
  book4,
}:
runCommand "book4-edge-ath12k-board"
  {
    nativeBuildInputs = [
      python3
      zstd
    ];
  }
  ''
    stock=${linux-firmware}/lib/firmware/ath12k/WCN7850/hw2.0/board-2.bin
    [ -e "$stock" ] || stock="$stock.zst"
    [ -e "$stock" ] || { echo "no WCN7850 board-2.bin in linux-firmware" >&2; exit 1; }

    mkdir work && cd work
    cp ${book4}/scripts/make-board-2.sh ${book4}/scripts/ath12k-bdencoder .
    chmod +w ./*
    patchShebangs .
    bash ./make-board-2.sh "$stock"

    install -Dm644 board-2.bin $out/lib/firmware/ath12k/WCN7850/hw2.0/board-2.bin
  ''

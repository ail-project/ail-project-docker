#!/bin/sh
set -eu

# Install only the compiled browser assets consumed by AIL.
while read -r digest url; do
    dest=$(basename "$url" .tgz)
    curl --fail --silent --show-error --location --retry 3 "$url" -o package.tgz
    echo "$digest  package.tgz" | sha512sum -c -
    mkdir "$dest"
    tar -xzf package.tgz --strip-components=1 -C "$dest"
done < checksums

mkdir -p static/css static/js
cp fontawesome-free-*/css/all.min.css static/css/font-awesome.min.css
cp -r fontawesome-free-*/webfonts static/
cp bootstrap-*/dist/css/bootstrap.min.css static/css/bootstrap4.min.css
cp bootstrap-*/dist/js/bootstrap.min.js static/js/bootstrap4.min.js
cp d3-5.*/dist/d3.min.js static/js/
cp d3-7.*/dist/d3.min.js static/js/d3.v7.min.js
cp datatables.net-bs4-*/css/dataTables.bootstrap4.min.css static/css/dataTables.bootstrap.min.css
cp datatables.net-bs4-*/js/dataTables.bootstrap4.min.js static/js/dataTables.bootstrap.min.js
cp datatables.net-1.*/js/jquery.dataTables.min.js static/js/
cp echarts-*/dist/echarts.min.js static/js/
cp jquery-*/dist/jquery.js static/js/
cp v0.20.0/dist/daterangepicker.min.css static/css/
cp v0.20.0/dist/jquery.daterangepicker.min.js static/js/
cp moment-*/min/moment.min.js static/js/
cp popper.js-*/dist/umd/popper.min.js static/js/

mkdir -p output/ail/var/www output/nltk_data/tokenizers
mv static output/ail/var/www/
curl --fail --silent --show-error --location --retry 3 \
    https://raw.githubusercontent.com/nltk/nltk_data/550b6625bcef1f2abff2ff770a5a0d272c9c6b2a/packages/tokenizers/punkt_tab.zip \
    -o punkt_tab.zip
echo "e57f64187974277726a3417ca6f181ec5403676c717672eef6a748a7b20e0106  punkt_tab.zip" | sha256sum -c -
python -m zipfile -e punkt_tab.zip output/nltk_data/tokenizers

# Both domain workers otherwise download this list concurrently on first boot.
curl --fail --silent --show-error --location --retry 3 \
    https://data.iana.org/TLD/tlds-alpha-by-domain.txt -o output/tlds
grep -qx COM output/tlds

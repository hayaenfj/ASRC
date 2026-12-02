#!/bin/sh
set -eu
printf '%s\n' '<!doctype html><div id="result">pending</div><script>document.getElementById("result").textContent="ASRC-JAVASCRIPT-PASS"</script>' > /work/page.html
chromium-headless-shell --disable-gpu --dump-dom file:///work/page.html > /work/dom.html
grep -q '<div id="result">ASRC-JAVASCRIPT-PASS</div>' /work/dom.html

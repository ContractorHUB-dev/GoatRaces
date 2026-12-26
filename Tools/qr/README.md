# Checking the QR code reader

The staff page reads a winner's coupon out of a photograph with the JavaScript in
`GoatRaces/QRReaderScript.swift`. These two files check it away from a phone:

    # 1. Codes from CoreImage, the generator the app uses, as grids of modules
    xcrun swift Tools/qr/make_codes.swift > /tmp/codes.jsonl

    # 2. The reader on its own, out of the Swift file
    python3 -c "import re; s=open('GoatRaces/QRReaderScript.swift').read(); print(re.search(r'#\"\"\"\n(.*)\n\"\"\"#', s, re.S)[1])" > /tmp/reader.js

    # 3. Clean grids, damaged grids, and made-up photographs (at an angle, blurred, dim); 100 of each kind
    node Tools/qr/test_reader.js /tmp/reader.js /tmp/codes.jsonl 100

It prints how many of each kind were read and ends with "no failures" if nothing was read
wrongly. A made-up photograph is not a real one: the last word is a phone pointed at a phone.
The app's own tests also run the reader (in JavaScriptCore) on the coupon codes the app serves.

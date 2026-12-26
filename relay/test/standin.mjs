// A local relay for developing against the Apple TV simulator:
//
//   node relay/test/standin.mjs [port]
//
// then give the app the address 127.0.0.1:<port> (Back Office → Phone control → Public address).

import { start } from "./runtime.mjs";

const relay = await start({ port: Number(process.argv[2]) || 8787 });
console.log(`Goat Races relay stand-in on http://127.0.0.1:${relay.port}`);

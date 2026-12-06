// Web APIs go on the global object before any library loads: some use atob or TextDecoder as
// they start.

import { installGlobals } from './web/globals.js';

installGlobals();

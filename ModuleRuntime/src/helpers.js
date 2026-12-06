// Helpers module code calls by name: unpacking packed scripts and AES as Mangayomi offers them.

import CryptoJS from 'crypto-js';
import { gcm } from '@noble/ciphers/aes.js';
import { base64ToBytes, utf8Decode } from './web/encoding.js';

const ALPHABET62 = '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
const ALPHABET95 = ' !"#$%&\'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~';

function unbase(word, radix) {
  if (radix <= 36) return parseInt(word, radix);
  const alphabet = radix <= 62 ? ALPHABET62 : ALPHABET95;
  let value = 0;
  for (const char of word) value = value * radix + alphabet.indexOf(char);
  return value;
}

const PACKED = /}\s*\(\s*(['"])((?:\\.|(?!\1)[\s\S])*)\1\s*,\s*(\d+|\[\])\s*,\s*(\d+)\s*,\s*(['"])((?:\\.|(?!\5)[\s\S])*)\5\.split\(\s*['"]\|['"]\s*\)/;

/** Unpacks a script packed with Dean Edwards' packer; "" when it isn't packed. */
export function unpackJs(script) {
  const match = PACKED.exec(String(script ?? ''));
  if (!match) return '';
  const payload = match[2].replace(/\\(['"\\])/g, '$1');
  const radix = match[3] === '[]' ? 62 : parseInt(match[3], 10);
  const count = parseInt(match[4], 10);
  const symbols = match[6].split('|');
  if (symbols.length !== count && symbols.length < count) {
    while (symbols.length < count) symbols.push('');
  }
  const pattern = radix > 62 ? /[\x21-\x7e]+/g : /\b\w+\b/g;
  return payload.replace(pattern, (word) => {
    const index = unbase(word, radix);
    return Number.isFinite(index) && symbols[index] ? symbols[index] : word;
  });
}

/** Unpacks every packed script in a block and joins them. */
export function unpackJsAndCombine(block) {
  const text = String(block ?? '');
  const parts = [];
  const finder = /eval\(function\(p,a,c,k,e,[rd]\)[\s\S]*?\.split\(['"]\|['"]\)[^)]*\)\)/g;
  let found;
  while ((found = finder.exec(text)) !== null) {
    const unpacked = unpackJs(found[0]);
    if (unpacked) parts.push(unpacked);
  }
  return parts.join(' ');
}

/** AES-CBC with a UTF-8 key and IV: base64 out when encrypting, text out when decrypting. */
export function cryptoHandler(text, iv, secretKey, encrypt) {
  try {
    const key = CryptoJS.enc.Utf8.parse(String(secretKey));
    const options = { iv: CryptoJS.enc.Utf8.parse(String(iv)), mode: CryptoJS.mode.CBC, padding: CryptoJS.pad.Pkcs7 };
    if (encrypt) return CryptoJS.AES.encrypt(String(text), key, options).toString();
    return CryptoJS.AES.decrypt(String(text), key, options).toString(CryptoJS.enc.Utf8);
  } catch {
    return text;
  }
}

export function encryptAESCryptoJS(plainText, passphrase) {
  try {
    return CryptoJS.AES.encrypt(String(plainText), String(passphrase)).toString();
  } catch {
    return '';
  }
}

export function decryptAESCryptoJS(encrypted, passphrase) {
  try {
    return CryptoJS.AES.decrypt(String(encrypted), String(passphrase)).toString(CryptoJS.enc.Utf8);
  } catch {
    return '';
  }
}

function hexToBytes(hex) {
  const clean = String(hex).replace(/[^0-9a-fA-F]/g, '');
  const out = new Uint8Array(clean.length >> 1);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(clean.substr(i * 2, 2), 16);
  return out;
}

/** AES-GCM: `encrypted` in base64 (or hex), key and IV in hex, the tag appended or given. */
export function decryptAESGCM(encrypted, keyHex, ivHex, tagHex = '') {
  try {
    const raw = /^[0-9a-fA-F]+$/.test(String(encrypted)) ? hexToBytes(encrypted) : base64ToBytes(encrypted);
    const tag = tagHex ? hexToBytes(tagHex) : new Uint8Array(0);
    const data = new Uint8Array(raw.length + tag.length);
    data.set(raw);
    data.set(tag, raw.length);
    return utf8Decode(gcm(hexToBytes(keyHex), hexToBytes(ivHex)).decrypt(data));
  } catch {
    return '';
  }
}

export { CryptoJS, gcm };

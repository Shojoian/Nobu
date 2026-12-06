package nobuyomi.host.crypto

import java.security.AlgorithmParameters
import java.security.Key
import java.security.Provider
import java.security.SecureRandom
import java.security.spec.AlgorithmParameterSpec
import javax.crypto.Cipher
import javax.crypto.CipherSpi

/**
 * The "PKCS7Padding" cipher names Android's BouncyCastle provider accepts. Java only knows the same
 * padding as "PKCS5Padding" (for block ciphers they are identical), so extensions asking for
 * `AES/CBC/PKCS7Padding` failed with "Cannot find any provider". It is registered as "BC" too,
 * since some extensions name that provider.
 */
class Pkcs7Provider : Provider("BC", "1.0", "PKCS7Padding names for the JDK's ciphers") {
    init {
        for (algorithm in listOf("AES", "DES", "DESede", "Blowfish")) {
            for (mode in listOf("CBC", "ECB", "CFB", "OFB", "PCBC")) {
                val modeClass = mode.lowercase().replaceFirstChar { it.uppercase() }
                put("Cipher.$algorithm/$mode/PKCS7Padding", Pkcs7Cipher::class.java.name + "$" + modeClass)
            }
        }
    }
}

/**
 * Hands every call to the JDK's cipher with PKCS5Padding in place of PKCS7Padding. Found by its full
 * transformation name, a cipher isn't told its mode, so each mode has its own class.
 */
open class Pkcs7Cipher(private var mode: String) : CipherSpi() {
    class Cbc : Pkcs7Cipher("CBC")

    class Ecb : Pkcs7Cipher("ECB")

    class Cfb : Pkcs7Cipher("CFB")

    class Ofb : Pkcs7Cipher("OFB")

    class Pcbc : Pkcs7Cipher("PCBC")

    private var algorithm = "AES"
    private var delegate: Cipher? = null

    private fun cipher(): Cipher =
        delegate ?: Cipher.getInstance("$algorithm/$mode/PKCS5Padding").also { delegate = it }

    // The algorithm comes from the key at init.
    override fun engineSetMode(mode: String) {
        this.mode = mode.uppercase()
        delegate = null
    }

    override fun engineSetPadding(padding: String) {}

    override fun engineGetBlockSize(): Int = delegate?.blockSize ?: 16

    override fun engineGetOutputSize(inputLen: Int): Int = cipher().getOutputSize(inputLen)

    override fun engineGetIV(): ByteArray? = delegate?.iv

    override fun engineGetParameters(): AlgorithmParameters? = delegate?.parameters

    private fun prepare(key: Key) {
        val keyAlgorithm = key.algorithm.uppercase()
        if (keyAlgorithm != algorithm.uppercase()) {
            algorithm = key.algorithm
            delegate = null
        }
    }

    override fun engineInit(opmode: Int, key: Key, random: SecureRandom?) {
        prepare(key)
        cipher().init(opmode, key, random ?: SecureRandom())
    }

    override fun engineInit(opmode: Int, key: Key, params: AlgorithmParameterSpec?, random: SecureRandom?) {
        prepare(key)
        cipher().init(opmode, key, params, random ?: SecureRandom())
    }

    override fun engineInit(opmode: Int, key: Key, params: AlgorithmParameters?, random: SecureRandom?) {
        prepare(key)
        cipher().init(opmode, key, params, random ?: SecureRandom())
    }

    override fun engineUpdate(input: ByteArray, inputOffset: Int, inputLen: Int): ByteArray? =
        cipher().update(input, inputOffset, inputLen)

    override fun engineUpdate(input: ByteArray, inputOffset: Int, inputLen: Int, output: ByteArray, outputOffset: Int): Int =
        cipher().update(input, inputOffset, inputLen, output, outputOffset)

    override fun engineDoFinal(input: ByteArray?, inputOffset: Int, inputLen: Int): ByteArray =
        cipher().doFinal(input ?: ByteArray(0), inputOffset, inputLen)

    override fun engineDoFinal(input: ByteArray?, inputOffset: Int, inputLen: Int, output: ByteArray, outputOffset: Int): Int =
        cipher().doFinal(input ?: ByteArray(0), inputOffset, inputLen, output, outputOffset)
}

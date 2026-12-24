#import "wk26_stubs.h"
#include <CommonCrypto/CommonCryptor.h>
#include <CommonCrypto/CommonHMAC.h>
#include <pthread.h>

enum {
    wk26CCModeGCM = 11,
    wk26CCOAEPPadding = 1002,
    wk26CCPKCS1Padding = 1001,
    wk26CCRSAPSSPadding = 1005
};

extern CCCryptorStatus CCCryptorGCMAddIV(CCCryptorRef, const void *, size_t);
extern CCCryptorStatus CCCryptorGCMAddAAD(CCCryptorRef, const void *, size_t);
extern CCCryptorStatus CCCryptorGCMDecrypt(CCCryptorRef, const void *, size_t, void *);
extern CCCryptorStatus CCCryptorGCMFinal(CCCryptorRef, void *, size_t *);

typedef uint32_t wk26_digest_algorithm;
typedef struct wk26_kdf_parameters {
    uint8_t *salt;
    size_t saltLength;
    uint8_t *context;
    size_t contextLength;
} wk26_kdf_parameters;

typedef struct wk26_rsa_key {
    uint32_t magic;
    uint32_t type;
    void *pkey;
} wk26_rsa_key;

#define WK26_RSA_MAGIC 0x52534131u

typedef struct wk26_openssl {
    int available;
    void *handle;
    void *(*context_new_id)(int, void *);
    void *(*context_new)(void *, void *);
    void *(*context_new_from_name)(void *, const char *, const char *);
    void (*context_free)(void *);
    int (*keygen_init)(void *);
    int (*set_rsa_keygen_bits)(void *, int);
    int (*set1_rsa_keygen_pubexp)(void *, void *);
    int (*set_ec_paramgen_curve_nid)(void *, int);
    int (*keygen)(void *, void **);
    void (*pkey_free)(void *);
    int (*pkey_get_bits)(void *);
    int (*i2d_private_key)(void *, unsigned char **);
    int (*i2d_public_key)(void *, unsigned char **);
    void *(*d2i_private_key)(int, void **, const unsigned char **, long);
    void *(*d2i_public_key)(int, void **, const unsigned char **, long);
    int (*get_bn_param)(void *, const char *, void **);
    int (*get_octet_string_param)(void *, const char *, unsigned char *, size_t, size_t *);
    int (*fromdata_init)(void *);
    int (*fromdata)(void *, void **, int, void *);
    void *(*param_bld_new)(void);
    int (*param_bld_push_bn)(void *, const char *, void *);
    void *(*param_bld_to_param)(void *);
    void (*param_bld_free)(void *);
    void (*param_free)(void *);
    void *(*bn_new)(void);
    void (*bn_free)(void *);
    void (*bn_clear_free)(void *);
    int (*bn_set_word)(void *, unsigned long);
    void *(*bn_bin2bn)(const unsigned char *, int, void *);
    int (*bn_bn2bin)(const void *, unsigned char *);
    int (*bn_bn2binpad)(const void *, unsigned char *, int);
    int (*bn_num_bits)(const void *);
    void *(*bn_ctx_new)(void);
    void (*bn_ctx_free)(void *);
    int (*bn_sub_word)(void *, unsigned long);
    int (*bn_mul)(void *, const void *, const void *, void *);
    int (*bn_div)(void *, void *, const void *, const void *, void *);
    void *(*bn_mod_inverse)(void *, const void *, const void *, void *);
    int (*bn_copy)(void *, const void *);
    int (*bn_is_zero)(const void *);
    int (*encrypt_init)(void *);
    int (*encrypt)(void *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*decrypt_init)(void *);
    int (*decrypt)(void *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*sign_init)(void *);
    int (*sign)(void *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*verify_init)(void *);
    int (*verify)(void *, const unsigned char *, size_t, const unsigned char *, size_t);
    int (*set_rsa_padding)(void *, int);
    int (*set_rsa_oaep_md)(void *, const void *);
    int (*set_rsa_mgf1_md)(void *, const void *);
    int (*set0_rsa_oaep_label)(void *, void *, size_t);
    int (*set_signature_md)(void *, const void *);
    int (*set_rsa_pss_saltlen)(void *, int);
    const void *(*sha1)(void);
    const void *(*sha224)(void);
    const void *(*sha256)(void);
    const void *(*sha384)(void);
    const void *(*sha512)(void);
    void *(*crypto_malloc)(size_t, const char *, int);
    void (*crypto_free)(void *, const char *, int);
    int (*ec_cryptor_import_key)(uint32_t, const void *, size_t, uint32_t, void **);
    void (*ec_cryptor_release)(void *);
    int (*ec_cryptor_generate_pair)(size_t, void **, void **);
} wk26_openssl;

static wk26_openssl wk26_ssl;
static pthread_once_t wk26_ssl_once = PTHREAD_ONCE_INIT;

static void *wk26_load_symbol(void *handle, const char *name)
{
    return handle ? dlsym(handle, name) : NULL;
}

static void wk26_load_crypto(void)
{
    void *commonCrypto = dlopen("/usr/lib/system/libcommonCrypto.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (!commonCrypto)
        commonCrypto = dlopen("/usr/lib/libSystem.B.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (commonCrypto) {
        wk26_ssl.ec_cryptor_import_key = wk26_load_symbol(commonCrypto, "CCECCryptorImportKey");
        wk26_ssl.ec_cryptor_release = wk26_load_symbol(commonCrypto, "CCECCryptorRelease");
        wk26_ssl.ec_cryptor_generate_pair = wk26_load_symbol(commonCrypto, "CCECCryptorGeneratePair");
    }
    void *handle = dlopen("/usr/lib/libcrypto.3.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (!handle)
        return;
    wk26_ssl.handle = handle;
    wk26_ssl.context_new_id = wk26_load_symbol(handle, "EVP_PKEY_CTX_new_id");
    wk26_ssl.context_new = wk26_load_symbol(handle, "EVP_PKEY_CTX_new");
    wk26_ssl.context_new_from_name = wk26_load_symbol(handle, "EVP_PKEY_CTX_new_from_name");
    wk26_ssl.context_free = wk26_load_symbol(handle, "EVP_PKEY_CTX_free");
    wk26_ssl.keygen_init = wk26_load_symbol(handle, "EVP_PKEY_keygen_init");
    wk26_ssl.set_rsa_keygen_bits = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_rsa_keygen_bits");
    wk26_ssl.set1_rsa_keygen_pubexp = wk26_load_symbol(handle, "EVP_PKEY_CTX_set1_rsa_keygen_pubexp");
    wk26_ssl.set_ec_paramgen_curve_nid = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_ec_paramgen_curve_nid");
    wk26_ssl.keygen = wk26_load_symbol(handle, "EVP_PKEY_keygen");
    wk26_ssl.pkey_free = wk26_load_symbol(handle, "EVP_PKEY_free");
    wk26_ssl.pkey_get_bits = wk26_load_symbol(handle, "EVP_PKEY_get_bits");
    wk26_ssl.i2d_private_key = wk26_load_symbol(handle, "i2d_PrivateKey");
    wk26_ssl.i2d_public_key = wk26_load_symbol(handle, "i2d_PublicKey");
    wk26_ssl.d2i_private_key = wk26_load_symbol(handle, "d2i_PrivateKey");
    wk26_ssl.d2i_public_key = wk26_load_symbol(handle, "d2i_PublicKey");
    wk26_ssl.get_bn_param = wk26_load_symbol(handle, "EVP_PKEY_get_bn_param");
    wk26_ssl.get_octet_string_param = wk26_load_symbol(handle, "EVP_PKEY_get_octet_string_param");
    wk26_ssl.fromdata_init = wk26_load_symbol(handle, "EVP_PKEY_fromdata_init");
    wk26_ssl.fromdata = wk26_load_symbol(handle, "EVP_PKEY_fromdata");
    wk26_ssl.param_bld_new = wk26_load_symbol(handle, "OSSL_PARAM_BLD_new");
    wk26_ssl.param_bld_push_bn = wk26_load_symbol(handle, "OSSL_PARAM_BLD_push_BN");
    wk26_ssl.param_bld_to_param = wk26_load_symbol(handle, "OSSL_PARAM_BLD_to_param");
    wk26_ssl.param_bld_free = wk26_load_symbol(handle, "OSSL_PARAM_BLD_free");
    wk26_ssl.param_free = wk26_load_symbol(handle, "OSSL_PARAM_free");
    wk26_ssl.bn_new = wk26_load_symbol(handle, "BN_new");
    wk26_ssl.bn_free = wk26_load_symbol(handle, "BN_free");
    wk26_ssl.bn_clear_free = wk26_load_symbol(handle, "BN_clear_free");
    wk26_ssl.bn_set_word = wk26_load_symbol(handle, "BN_set_word");
    wk26_ssl.bn_bin2bn = wk26_load_symbol(handle, "BN_bin2bn");
    wk26_ssl.bn_bn2bin = wk26_load_symbol(handle, "BN_bn2bin");
    wk26_ssl.bn_bn2binpad = wk26_load_symbol(handle, "BN_bn2binpad");
    wk26_ssl.bn_num_bits = wk26_load_symbol(handle, "BN_num_bits");
    wk26_ssl.bn_ctx_new = wk26_load_symbol(handle, "BN_CTX_new");
    wk26_ssl.bn_ctx_free = wk26_load_symbol(handle, "BN_CTX_free");
    wk26_ssl.bn_sub_word = wk26_load_symbol(handle, "BN_sub_word");
    wk26_ssl.bn_mul = wk26_load_symbol(handle, "BN_mul");
    wk26_ssl.bn_div = wk26_load_symbol(handle, "BN_div");
    wk26_ssl.bn_mod_inverse = wk26_load_symbol(handle, "BN_mod_inverse");
    wk26_ssl.bn_copy = wk26_load_symbol(handle, "BN_copy");
    wk26_ssl.bn_is_zero = wk26_load_symbol(handle, "BN_is_zero");
    wk26_ssl.encrypt_init = wk26_load_symbol(handle, "EVP_PKEY_encrypt_init");
    wk26_ssl.encrypt = wk26_load_symbol(handle, "EVP_PKEY_encrypt");
    wk26_ssl.decrypt_init = wk26_load_symbol(handle, "EVP_PKEY_decrypt_init");
    wk26_ssl.decrypt = wk26_load_symbol(handle, "EVP_PKEY_decrypt");
    wk26_ssl.sign_init = wk26_load_symbol(handle, "EVP_PKEY_sign_init");
    wk26_ssl.sign = wk26_load_symbol(handle, "EVP_PKEY_sign");
    wk26_ssl.verify_init = wk26_load_symbol(handle, "EVP_PKEY_verify_init");
    wk26_ssl.verify = wk26_load_symbol(handle, "EVP_PKEY_verify");
    wk26_ssl.set_rsa_padding = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_rsa_padding");
    wk26_ssl.set_rsa_oaep_md = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_rsa_oaep_md");
    wk26_ssl.set_rsa_mgf1_md = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_rsa_mgf1_md");
    wk26_ssl.set0_rsa_oaep_label = wk26_load_symbol(handle, "EVP_PKEY_CTX_set0_rsa_oaep_label");
    wk26_ssl.set_signature_md = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_signature_md");
    wk26_ssl.set_rsa_pss_saltlen = wk26_load_symbol(handle, "EVP_PKEY_CTX_set_rsa_pss_saltlen");
    wk26_ssl.sha1 = wk26_load_symbol(handle, "EVP_sha1");
    wk26_ssl.sha224 = wk26_load_symbol(handle, "EVP_sha224");
    wk26_ssl.sha256 = wk26_load_symbol(handle, "EVP_sha256");
    wk26_ssl.sha384 = wk26_load_symbol(handle, "EVP_sha384");
    wk26_ssl.sha512 = wk26_load_symbol(handle, "EVP_sha512");
    wk26_ssl.crypto_malloc = wk26_load_symbol(handle, "CRYPTO_malloc");
    wk26_ssl.crypto_free = wk26_load_symbol(handle, "CRYPTO_free");
    if (!wk26_ssl.bn_new || !wk26_ssl.context_new_id || !wk26_ssl.pkey_free || !wk26_ssl.sha256)
        return;
    wk26_ssl.available = 1;
}

static void wk26_rsa_load(void)
{
    pthread_once(&wk26_ssl_once, wk26_load_crypto);
}

static const void *wk26_digest_function(wk26_digest_algorithm digest)
{
    switch (digest) {
    case 8: return wk26_ssl.sha1 ? wk26_ssl.sha1() : NULL;
    case 9: return wk26_ssl.sha224 ? wk26_ssl.sha224() : NULL;
    case 10: return wk26_ssl.sha256 ? wk26_ssl.sha256() : NULL;
    case 11: return wk26_ssl.sha384 ? wk26_ssl.sha384() : NULL;
    case 12: return wk26_ssl.sha512 ? wk26_ssl.sha512() : NULL;
    default: return NULL;
    }
}

static int wk26_digest_hmac_algorithm(wk26_digest_algorithm digest)
{
    switch (digest) {
    case 8: return kCCHmacAlgSHA1;
    case 9: return kCCHmacAlgSHA224;
    case 10: return kCCHmacAlgSHA256;
    case 11: return kCCHmacAlgSHA384;
    case 12: return kCCHmacAlgSHA512;
    default: return -1;
    }
}

static size_t wk26_digest_length(wk26_digest_algorithm digest)
{
    switch (digest) {
    case 8: return 20;
    case 9: return 28;
    case 10: return 32;
    case 11: return 48;
    case 12: return 64;
    default: return 0;
    }
}

CCCryptorStatus CCCryptorGCMOneshotDecrypt(CCAlgorithm alg, const void *key, size_t keyLength, const void *iv, size_t ivLength, const void *additionalData, size_t additionalDataLength, const void *dataIn, size_t dataInLength, void *dataOut, const void *tagIn, size_t tagLength)
{
    if (!key || !dataIn || !dataOut || !tagIn || tagLength < 1 || tagLength > 16)
        return kCCParamError;
    CCCryptorRef cryptor = NULL;
    CCCryptorStatus status = CCCryptorCreateWithMode(kCCDecrypt, wk26CCModeGCM, alg, 0, NULL, key, keyLength, NULL, 0, 0, 0, &cryptor);
    if (status != kCCSuccess)
        return status;
    if (iv && ivLength && (status = CCCryptorGCMAddIV(cryptor, iv, ivLength)) != kCCSuccess) {
        CCCryptorRelease(cryptor);
        return status;
    }
    if (additionalData && additionalDataLength && (status = CCCryptorGCMAddAAD(cryptor, additionalData, additionalDataLength)) != kCCSuccess) {
        CCCryptorRelease(cryptor);
        return status;
    }
    if (dataInLength && (status = CCCryptorGCMDecrypt(cryptor, dataIn, dataInLength, dataOut)) != kCCSuccess) {
        CCCryptorRelease(cryptor);
        return status;
    }
    uint8_t computed[16];
    size_t computedLength = sizeof(computed);
    status = CCCryptorGCMFinal(cryptor, computed, &computedLength);
    CCCryptorRelease(cryptor);
    if (status != kCCSuccess)
        return status;
    if (computedLength != tagLength || timingsafe_bcmp(computed, tagIn, tagLength) != 0) {
        memset(dataOut, 0, dataInLength);
        return kCCUnimplemented;
    }
    return kCCSuccess;
}

int CCKeyDerivationHMac(uint32_t algorithm, wk26_digest_algorithm digest, unsigned rounds, const void *keyDerivationKey, size_t keyDerivationKeyLength, const void *label, size_t labelLength, const void *context, size_t contextLength, const void *iv, size_t ivLength, const void *salt, size_t saltLength, void *derivedKey, size_t derivedKeyLength)
{
    (void)rounds;
    (void)label;
    (void)labelLength;
    (void)iv;
    (void)ivLength;
    if (algorithm != 6)
        return -4304;
    if (!derivedKey || derivedKeyLength == 0)
        return -4300;
    int hmacAlgorithm = wk26_digest_hmac_algorithm(digest);
    size_t hashLength = wk26_digest_length(digest);
    if (hmacAlgorithm < 0 || hashLength == 0)
        return -4300;
    if (derivedKeyLength > hashLength * 255)
        return -4300;
    uint8_t prk[64];
    if (salt && saltLength)
        CCHmac((CCHmacAlgorithm)hmacAlgorithm, salt, saltLength, keyDerivationKey, keyDerivationKeyLength, prk);
    else {
        uint8_t zero[64] = { 0 };
        CCHmac((CCHmacAlgorithm)hmacAlgorithm, zero, hashLength, keyDerivationKey, keyDerivationKeyLength, prk);
    }
    CCHmacContext hmac;
    uint8_t previous[64];
    uint8_t counter = 1;
    size_t written = 0;
    CCHmacInit(&hmac, (CCHmacAlgorithm)hmacAlgorithm, prk, hashLength);
    if (context && contextLength)
        CCHmacUpdate(&hmac, context, contextLength);
    CCHmacUpdate(&hmac, &counter, 1);
    CCHmacFinal(&hmac, previous);
    size_t block = derivedKeyLength < hashLength ? derivedKeyLength : hashLength;
    memcpy(derivedKey, previous, block);
    written = block;
    while (written < derivedKeyLength) {
        counter++;
        CCHmacInit(&hmac, (CCHmacAlgorithm)hmacAlgorithm, prk, hashLength);
        CCHmacUpdate(&hmac, previous, hashLength);
        if (context && contextLength)
            CCHmacUpdate(&hmac, context, contextLength);
        CCHmacUpdate(&hmac, &counter, 1);
        CCHmacFinal(&hmac, previous);
        size_t remaining = derivedKeyLength - written;
        block = remaining < hashLength ? remaining : hashLength;
        memcpy((uint8_t *)derivedKey + written, previous, block);
        written += block;
    }
    memset(prk, 0, sizeof(prk));
    memset(previous, 0, sizeof(previous));
    return 0;
}

int CCKDFParametersCreateHkdf(wk26_kdf_parameters **parameters, const void *salt, size_t saltLength, const void *context, size_t contextLength)
{
    if (!parameters)
        return -4300;
    wk26_kdf_parameters *created = calloc(1, sizeof(*created));
    if (!created)
        return -4301;
    if (salt && saltLength) {
        created->salt = malloc(saltLength);
        if (!created->salt) {
            free(created);
            return -4301;
        }
        memcpy(created->salt, salt, saltLength);
        created->saltLength = saltLength;
    }
    if (context && contextLength) {
        created->context = malloc(contextLength);
        if (!created->context) {
            free(created->salt);
            free(created);
            return -4301;
        }
        memcpy(created->context, context, contextLength);
        created->contextLength = contextLength;
    }
    *parameters = created;
    return 0;
}

void CCKDFParametersDestroy(wk26_kdf_parameters *parameters)
{
    if (!parameters)
        return;
    if (parameters->salt) {
        memset(parameters->salt, 0, parameters->saltLength);
        free(parameters->salt);
    }
    if (parameters->context) {
        memset(parameters->context, 0, parameters->contextLength);
        free(parameters->context);
    }
    free(parameters);
}

int CCDeriveKey(const wk26_kdf_parameters *parameters, wk26_digest_algorithm digest, const void *keyDerivationKey, size_t keyDerivationKeyLength, void *derivedKey, size_t derivedKeyLength)
{
    if (!parameters)
        return -4300;
    return CCKeyDerivationHMac(6, digest, 0, keyDerivationKey, keyDerivationKeyLength, NULL, 0, parameters->context, parameters->contextLength, NULL, 0, parameters->salt, parameters->saltLength, derivedKey, derivedKeyLength);
}

typedef int CCRNGStatus;

CCRNGStatus CCRandomGenerateBytes(void *bytes, size_t count)
{
    if (bytes && count)
        arc4random_buf(bytes, count);
    return 0;
}

static int wk26_ccrng_generate(int rng, size_t count, void *buffer)
{
    if (!buffer)
        return -1;
    if (count)
        arc4random_buf(buffer, count);
    return 0;
}

struct wk26_ccrng_container {
    int (*generate)(int, size_t, void *);
};

static struct wk26_ccrng_container wk26_the_ccrng = { wk26_ccrng_generate };

struct wk26_ccrng_container *ccrng(void *output)
{
    if (output)
        *(int *)output = 0;
    return &wk26_the_ccrng;
}

int cccurve25519(void) { return -1; }
int cccurve25519_make_pub(void) { return -1; }
int cccurve25519_make_key_pair(void) { return -1; }
int cced25519_make_key_pair(void) { return -1; }
int cced25519_make_pub(void) { return -1; }
int cced25519_sign(void) { return -1; }
int cced25519_verify(void) { return -1; }

static void *wk26_rsa_public_copy(void *pkey)
{
    if (!pkey || !wk26_ssl.i2d_public_key || !wk26_ssl.d2i_public_key)
        return NULL;
    unsigned char *encoded = NULL;
    int length = wk26_ssl.i2d_public_key(pkey, &encoded);
    if (length < 1 || !encoded)
        return NULL;
    const unsigned char *cursor = encoded;
    void *publicKey = NULL;
    void *result = wk26_ssl.d2i_public_key(6, &publicKey, &cursor, length);
    if (wk26_ssl.crypto_free)
        wk26_ssl.crypto_free(encoded, "wk26", 0);
    return result;
}

static wk26_rsa_key *wk26_rsa_create_key(uint32_t type, void *pkey)
{
    wk26_rsa_key *key = calloc(1, sizeof(*key));
    if (!key)
        return NULL;
    key->magic = WK26_RSA_MAGIC;
    key->type = type;
    key->pkey = pkey;
    return key;
}

static int wk26_rsa_param_out(void *pkey, const char *name, unsigned char *output, size_t *outputLength)
{
    if (!pkey || !name || !outputLength || !wk26_ssl.get_bn_param || !wk26_ssl.bn_num_bits || !wk26_ssl.bn_bn2bin)
        return -4300;
    void *parameter = NULL;
    if (!wk26_ssl.get_bn_param(pkey, name, &parameter) || !parameter)
        return -4300;
    size_t length = (size_t)(wk26_ssl.bn_num_bits(parameter) + 7) >> 3;
    int status = 0;
    if (output) {
        if (*outputLength < length) {
            status = -4301;
        } else {
            wk26_ssl.bn_bn2bin(parameter, output);
        }
    }
    if (status == 0)
        *outputLength = length;
    wk26_ssl.bn_clear_free(parameter);
    return status;
}

int CCRSACryptorGeneratePair(size_t keysize, uint32_t exponent, wk26_rsa_key **publicKey, wk26_rsa_key **privateKey)
{
    if (!publicKey || !privateKey)
        return -4300;
    *publicKey = NULL;
    *privateKey = NULL;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    if (keysize < 512 || exponent < 3 || !(exponent & 1))
        return -4300;
    void *context = wk26_ssl.context_new_id(6, NULL);
    if (!context)
        return -4302;
    int status = -4304;
    void *pkey = NULL;
    void *publicFactor = NULL;
    if (wk26_ssl.keygen_init(context) > 0 && wk26_ssl.set_rsa_keygen_bits(context, (int)keysize) > 0) {
        publicFactor = wk26_ssl.bn_new();
        if (publicFactor && wk26_ssl.bn_set_word(publicFactor, exponent) && wk26_ssl.set1_rsa_keygen_pubexp(context, publicFactor) > 0 && wk26_ssl.keygen(context, &pkey) > 0 && pkey) {
            void *publicPkey = wk26_rsa_public_copy(pkey);
            if (publicPkey) {
                wk26_rsa_key *privateObject = wk26_rsa_create_key(1, pkey);
                wk26_rsa_key *publicObject = wk26_rsa_create_key(0, publicPkey);
                if (privateObject && publicObject) {
                    *privateKey = privateObject;
                    *publicKey = publicObject;
                    status = 0;
                    pkey = NULL;
                } else {
                    if (privateObject) {
                        wk26_ssl.pkey_free(privateObject->pkey);
                        free(privateObject);
                    }
                    if (publicObject) {
                        wk26_ssl.pkey_free(publicObject->pkey);
                        free(publicObject);
                    }
                    wk26_ssl.pkey_free(publicPkey);
                    status = -4302;
                }
            }
        }
    }
    if (publicFactor)
        wk26_ssl.bn_clear_free(publicFactor);
    if (pkey)
        wk26_ssl.pkey_free(pkey);
    wk26_ssl.context_free(context);
    return status;
}

int CCRSACryptorImport(const void *keyData, size_t keyLength, wk26_rsa_key **key)
{
    if (!key)
        return -4300;
    *key = NULL;
    if (!keyData || keyLength < 1)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    const unsigned char *cursor = keyData;
    void *pkey = wk26_ssl.d2i_private_key ? wk26_ssl.d2i_private_key(6, NULL, &cursor, (long)keyLength) : NULL;
    uint32_t type = 1;
    if (!pkey) {
        cursor = keyData;
        pkey = wk26_ssl.d2i_public_key ? wk26_ssl.d2i_public_key(6, NULL, &cursor, (long)keyLength) : NULL;
        type = 0;
    }
    if (!pkey)
        return -4304;
    wk26_rsa_key *created = wk26_rsa_create_key(type, pkey);
    if (!created) {
        wk26_ssl.pkey_free(pkey);
        return -4302;
    }
    *key = created;
    return 0;
}

int CCRSACryptorExport(const wk26_rsa_key *key, void *output, size_t *outputLength)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !outputLength)
        return -4300;
    if (!key->pkey)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    unsigned char *encoded = NULL;
    int length = key->type == 1 && wk26_ssl.i2d_private_key
        ? wk26_ssl.i2d_private_key(key->pkey, &encoded)
        : (wk26_ssl.i2d_public_key ? wk26_ssl.i2d_public_key(key->pkey, &encoded) : 0);
    if (length < 1 || !encoded)
        return -4304;
    int status = 0;
    if (output) {
        if (*outputLength < (size_t)length) {
            status = -4301;
        } else {
            memcpy(output, encoded, (size_t)length);
        }
    }
    *outputLength = (size_t)length;
    if (encoded) {
        memset(encoded, 0, (size_t)length);
        if (wk26_ssl.crypto_free)
            wk26_ssl.crypto_free(encoded, "wk26", 0);
    }
    return status;
}

static void *wk26_make_rsa_key(int type, const uint8_t *modulus, size_t modulusLength, const uint8_t *exponent, size_t exponentLength, const uint8_t *p, size_t pLength, const uint8_t *q, size_t qLength, int *status)
{
    if (!wk26_ssl.bn_bin2bn || !wk26_ssl.param_bld_new || !wk26_ssl.param_bld_push_bn || !wk26_ssl.param_bld_to_param || !wk26_ssl.context_new_from_name || !wk26_ssl.fromdata_init || !wk26_ssl.fromdata) {
        *status = -4305;
        return NULL;
    }
    void *n = wk26_ssl.bn_bin2bn(modulus, (int)modulusLength, NULL);
    void *e = wk26_ssl.bn_bin2bn(exponent, (int)exponentLength, NULL);
    void *pBN = NULL;
    void *qBN = NULL;
    void *d = NULL;
    void *dmp1 = NULL;
    void *dmq1 = NULL;
    void *iqmp = NULL;
    void *pMinus1 = NULL;
    void *qMinus1 = NULL;
    void *phi = NULL;
    void *bnContext = NULL;
    void *builder = NULL;
    void *params = NULL;
    void *ctx = NULL;
    void *pkey = NULL;
    if (!n || !e)
        goto done;
    builder = wk26_ssl.param_bld_new();
    if (!builder)
        goto done;
    if (type == 1) {
        pBN = wk26_ssl.bn_bin2bn(p, (int)pLength, NULL);
        qBN = wk26_ssl.bn_bin2bn(q, (int)qLength, NULL);
        if (!pBN || !qBN || wk26_ssl.bn_is_zero(pBN) || wk26_ssl.bn_is_zero(qBN))
            goto done;
        pMinus1 = wk26_ssl.bn_new();
        qMinus1 = wk26_ssl.bn_new();
        phi = wk26_ssl.bn_new();
        d = wk26_ssl.bn_new();
        dmp1 = wk26_ssl.bn_new();
        dmq1 = wk26_ssl.bn_new();
        iqmp = wk26_ssl.bn_new();
        bnContext = wk26_ssl.bn_ctx_new();
        if (!pMinus1 || !qMinus1 || !phi || !d || !dmp1 || !dmq1 || !iqmp || !bnContext)
            goto done;
        if (!wk26_ssl.bn_copy(pMinus1, pBN) || !wk26_ssl.bn_copy(qMinus1, qBN))
            goto done;
        if (!wk26_ssl.bn_sub_word(pMinus1, 1) || !wk26_ssl.bn_sub_word(qMinus1, 1))
            goto done;
        if (!wk26_ssl.bn_mul(phi, pMinus1, qMinus1, bnContext))
            goto done;
        if (!wk26_ssl.bn_mod_inverse(d, e, phi, bnContext))
            goto done;
        if (!wk26_ssl.bn_mod_inverse(dmp1, e, pMinus1, bnContext))
            goto done;
        if (!wk26_ssl.bn_mod_inverse(dmq1, e, qMinus1, bnContext))
            goto done;
        if (!wk26_ssl.bn_mod_inverse(iqmp, qBN, pBN, bnContext))
            goto done;
    }
    if (!wk26_ssl.param_bld_push_bn(builder, "n", n) || !wk26_ssl.param_bld_push_bn(builder, "e", e))
        goto done;
    if (type == 1) {
        if (!wk26_ssl.param_bld_push_bn(builder, "d", d)
            || !wk26_ssl.param_bld_push_bn(builder, "rsa-factor1", pBN)
            || !wk26_ssl.param_bld_push_bn(builder, "rsa-factor2", qBN)
            || !wk26_ssl.param_bld_push_bn(builder, "rsa-exponent1", dmp1)
            || !wk26_ssl.param_bld_push_bn(builder, "rsa-exponent2", dmq1)
            || !wk26_ssl.param_bld_push_bn(builder, "rsa-coefficient1", iqmp))
            goto done;
    }
    params = wk26_ssl.param_bld_to_param(builder);
    if (!params)
        goto done;
    ctx = wk26_ssl.context_new_from_name(NULL, "RSA", NULL);
    if (!ctx)
        goto done;
    if (wk26_ssl.fromdata_init(ctx) <= 0)
        goto done;
    if (wk26_ssl.fromdata(ctx, &pkey, type == 1 ? 135 : 134, params) <= 0 || !pkey)
        goto done;
    *status = 0;
done:
    if (!pkey && *status == 0)
        *status = -4304;
    if (params && wk26_ssl.param_free)
        wk26_ssl.param_free(params);
    if (builder && wk26_ssl.param_bld_free)
        wk26_ssl.param_bld_free(builder);
    if (ctx && wk26_ssl.context_free)
        wk26_ssl.context_free(ctx);
    if (bnContext && wk26_ssl.bn_ctx_free)
        wk26_ssl.bn_ctx_free(bnContext);
    if (n) wk26_ssl.bn_clear_free(n);
    if (e) wk26_ssl.bn_clear_free(e);
    if (pBN) wk26_ssl.bn_clear_free(pBN);
    if (qBN) wk26_ssl.bn_clear_free(qBN);
    if (d) wk26_ssl.bn_clear_free(d);
    if (dmp1) wk26_ssl.bn_clear_free(dmp1);
    if (dmq1) wk26_ssl.bn_clear_free(dmq1);
    if (iqmp) wk26_ssl.bn_clear_free(iqmp);
    if (pMinus1) wk26_ssl.bn_clear_free(pMinus1);
    if (qMinus1) wk26_ssl.bn_clear_free(qMinus1);
    if (phi) wk26_ssl.bn_clear_free(phi);
    return pkey;
}

int CCRSACryptorCreateFromData(uint32_t keyType, const uint8_t *modulus, size_t modulusLength, const uint8_t *exponent, size_t exponentLength, const uint8_t *p, size_t pLength, const uint8_t *q, size_t qLength, wk26_rsa_key **key)
{
    if (!key)
        return -4300;
    *key = NULL;
    if (keyType > 1 || modulusLength > 4096 || exponentLength > 4096 || pLength > 4096 || qLength > 4096)
        return -4300;
    if (!modulus || !modulusLength || !exponent || !exponentLength)
        return -4300;
    if (keyType == 1 && (!p || !pLength || !q || !qLength))
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    int status = -4304;
    void *pkey = wk26_make_rsa_key((int)keyType, modulus, modulusLength, exponent, exponentLength, p, pLength, q, qLength, &status);
    if (!pkey)
        return status;
    wk26_rsa_key *created = wk26_rsa_create_key(keyType, pkey);
    if (!created) {
        wk26_ssl.pkey_free(pkey);
        return -4302;
    }
    *key = created;
    return 0;
}

int CCRSAGetKeyComponents(const wk26_rsa_key *key, uint8_t *modulus, size_t *modulusLength, uint8_t *exponent, size_t *exponentLength, uint8_t *p, size_t *pLength, uint8_t *q, size_t *qLength)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey)
        return -4300;
    if (!modulusLength || (exponentLength && (!modulus || !modulusLength)))
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    int status = wk26_rsa_param_out(key->pkey, "n", modulus, modulusLength);
    if (status)
        return status;
    if (key->type == 1) {
        status = wk26_rsa_param_out(key->pkey, "d", exponent, exponentLength);
        if (status)
            return status;
        if (pLength) {
            status = wk26_rsa_param_out(key->pkey, "rsa-factor1", p, pLength);
            if (status)
                return status;
        }
        if (qLength)
            return wk26_rsa_param_out(key->pkey, "rsa-factor2", q, qLength);
    } else {
        return wk26_rsa_param_out(key->pkey, "e", exponent, exponentLength);
    }
    return 0;
}

int CCRSAGetCRTComponentsSizes(const wk26_rsa_key *key, size_t *dmp1Length, size_t *dmq1Length, size_t *iqmpLength)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey || key->type != 1)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    size_t temporary = 0;
    int status = wk26_rsa_param_out(key->pkey, "rsa-exponent1", NULL, dmp1Length ? dmp1Length : &temporary);
    if (status)
        return status;
    status = wk26_rsa_param_out(key->pkey, "rsa-exponent2", NULL, dmq1Length ? dmq1Length : &temporary);
    if (status)
        return status;
    return wk26_rsa_param_out(key->pkey, "rsa-coefficient1", NULL, iqmpLength ? iqmpLength : &temporary);
}

int CCRSAGetCRTComponents(const wk26_rsa_key *key, void *dmp1, size_t dmp1Size, void *dmq1, size_t dmq1Size, void *iqmp, size_t iqmpSize)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey || key->type != 1)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    size_t length = dmp1Size;
    int status = wk26_rsa_param_out(key->pkey, "rsa-exponent1", dmp1, &length);
    if (status)
        return status;
    length = dmq1Size;
    status = wk26_rsa_param_out(key->pkey, "rsa-exponent2", dmq1, &length);
    if (status)
        return status;
    length = iqmpSize;
    return wk26_rsa_param_out(key->pkey, "rsa-coefficient1", iqmp, &length);
}

uint32_t CCRSAGetKeyType(const wk26_rsa_key *key)
{
    if (key && key->magic == WK26_RSA_MAGIC && key->pkey)
        return key->type;
    return 99;
}

wk26_rsa_key *CCRSACryptorGetPublicKeyFromPrivateKey(wk26_rsa_key *key)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey)
        return NULL;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return NULL;
    void *publicKey = wk26_rsa_public_copy(key->pkey);
    if (!publicKey)
        return NULL;
    wk26_rsa_key *created = wk26_rsa_create_key(0, publicKey);
    if (!created) {
        wk26_ssl.pkey_free(publicKey);
        return NULL;
    }
    return created;
}

void CCRSACryptorRelease(wk26_rsa_key *key)
{
    if (!key || key->magic != WK26_RSA_MAGIC)
        return;
    if (key->pkey && wk26_ssl.pkey_free)
        wk26_ssl.pkey_free(key->pkey);
    free(key);
}

static int wk26_rsa_sig_ctx(void **outContext, int sign, const wk26_rsa_key *key, uint32_t padding, wk26_digest_algorithm digest, size_t saltLength)
{
    (void)saltLength;
    if (!outContext || !key || key->magic != WK26_RSA_MAGIC || !key->pkey)
        return -4300;
    if ((padding & ~4u) != 1001u || digest < 8 || digest > 12)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    void *context = wk26_ssl.context_new(key->pkey, NULL);
    if (!context)
        return -4302;
    int initialized = sign ? (wk26_ssl.sign_init ? wk26_ssl.sign_init(context) : 0)
                           : (wk26_ssl.verify_init ? wk26_ssl.verify_init(context) : 0);
    if (initialized <= 0)
        goto fail;
    if (wk26_ssl.set_rsa_padding(context, padding == 1005 ? 6 : 1) <= 0)
        goto fail;
    const void *digestFunction = wk26_digest_function(digest);
    if (!digestFunction || !wk26_ssl.set_signature_md || wk26_ssl.set_signature_md(context, digestFunction) <= 0)
        goto fail;
    if (padding == 1005 && (!wk26_ssl.set_rsa_pss_saltlen || wk26_ssl.set_rsa_pss_saltlen(context, (int)saltLength) <= 0))
        goto fail;
    *outContext = context;
    return 0;
fail:
    wk26_ssl.context_free(context);
    return -4300;
}

int CCRSACryptorSign(wk26_rsa_key *key, uint32_t padding, const void *hash, size_t hashLength, wk26_digest_algorithm digest, size_t saltLength, void *signature, size_t *signatureLength)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey || !signature || !signatureLength || !hash || key->type != 1)
        return -4300;
    void *context = NULL;
    int status = wk26_rsa_sig_ctx(&context, 1, key, padding, digest, saltLength);
    if (status)
        return status;
    size_t length = *signatureLength;
    int result = wk26_ssl.sign(context, signature, &length, hash, hashLength);
    wk26_ssl.context_free(context);
    if (result <= 0)
        return -4304;
    *signatureLength = length;
    return 0;
}

int CCRSACryptorVerify(const wk26_rsa_key *key, uint32_t padding, const void *hash, size_t hashLength, wk26_digest_algorithm digest, size_t saltLength, const void *signature, size_t signatureLength)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey || !signature || !hash)
        return -4300;
    void *context = NULL;
    int status = wk26_rsa_sig_ctx(&context, 0, key, padding, digest, saltLength);
    if (status)
        return status;
    int result = wk26_ssl.verify(context, signature, signatureLength, hash, hashLength);
    wk26_ssl.context_free(context);
    return result == 1 ? 0 : -4304;
}

static int wk26_rsa_crypt(int decrypt, const wk26_rsa_key *key, uint32_t padding, const void *input, size_t inputLength, void *output, size_t *outputLength, const void *label, size_t labelLength, wk26_digest_algorithm digest)
{
    if (!key || key->magic != WK26_RSA_MAGIC || !key->pkey || !input || !output || !outputLength)
        return -4300;
    if (padding != 1001 && padding != 1002 && padding != 1005)
        return -4300;
    if (decrypt && key->type != 1)
        return -4300;
    if (!decrypt && key->type != 0 && key->type != 1)
        return -4300;
    wk26_rsa_load();
    if (!wk26_ssl.available)
        return -4305;
    void *context = wk26_ssl.context_new(key->pkey, NULL);
    if (!context)
        return -4302;
    int initialized = decrypt ? (wk26_ssl.decrypt_init ? wk26_ssl.decrypt_init(context) : 0)
                              : (wk26_ssl.encrypt_init ? wk26_ssl.encrypt_init(context) : 0);
    if (initialized <= 0) {
        wk26_ssl.context_free(context);
        return -4304;
    }
    if (padding == 1002) {
        const void *digestFunction = wk26_digest_function(digest);
        if (!digestFunction || !wk26_ssl.set_rsa_padding || wk26_ssl.set_rsa_padding(context, 4) <= 0
            || !wk26_ssl.set_rsa_oaep_md || wk26_ssl.set_rsa_oaep_md(context, digestFunction) <= 0
            || !wk26_ssl.set_rsa_mgf1_md || wk26_ssl.set_rsa_mgf1_md(context, digestFunction) <= 0) {
            wk26_ssl.context_free(context);
            return -4304;
        }
        if (label && labelLength && wk26_ssl.set0_rsa_oaep_label && wk26_ssl.crypto_malloc) {
            void *copy = wk26_ssl.crypto_malloc(labelLength, "wk26", 0);
            if (!copy) {
                wk26_ssl.context_free(context);
                return -4302;
            }
            memcpy(copy, label, labelLength);
            if (wk26_ssl.set0_rsa_oaep_label(context, copy, labelLength) <= 0) {
                wk26_ssl.context_free(context);
                return -4304;
            }
        }
    } else if (!wk26_ssl.set_rsa_padding || wk26_ssl.set_rsa_padding(context, 1) <= 0) {
        wk26_ssl.context_free(context);
        return -4304;
    }
    size_t length = *outputLength;
    int result = decrypt ? wk26_ssl.decrypt(context, output, &length, input, inputLength)
                         : wk26_ssl.encrypt(context, output, &length, input, inputLength);
    wk26_ssl.context_free(context);
    if (result <= 0)
        return -4304;
    *outputLength = length;
    return 0;
}

int CCRSACryptorEncrypt(const wk26_rsa_key *key, uint32_t padding, const void *plainText, size_t plainTextLength, void *cipherText, size_t *cipherTextLength, const void *tagData, size_t tagDataLength, wk26_digest_algorithm digest)
{
    return wk26_rsa_crypt(0, key, padding, plainText, plainTextLength, cipherText, cipherTextLength, tagData, tagDataLength, digest);
}

int CCRSACryptorDecrypt(const wk26_rsa_key *key, uint32_t padding, const void *cipherText, size_t cipherTextLength, void *plainText, size_t *plainTextLength, const void *tagData, size_t tagDataLength, wk26_digest_algorithm digest)
{
    return wk26_rsa_crypt(1, key, padding, cipherText, cipherTextLength, plainText, plainTextLength, tagData, tagDataLength, digest);
}

int CCECCryptorGeneratePair(size_t keysize, void **publicKey, void **privateKey)
{
    if (!publicKey || !privateKey)
        return -4300;
    *publicKey = NULL;
    *privateKey = NULL;
    wk26_rsa_load();
    if (keysize == 521) {
        if (!wk26_ssl.available || !wk26_ssl.ec_cryptor_import_key || !wk26_ssl.ec_cryptor_release || !wk26_ssl.set_ec_paramgen_curve_nid || !wk26_ssl.context_new_id || !wk26_ssl.keygen_init)
            return -4305;
        void *context = wk26_ssl.context_new_id(408, NULL);
        if (!context)
            return -4305;
        void *pkey = NULL;
        uint8_t buffer[199];
        memset(buffer, 0, sizeof(buffer));
        int status = -4304;
        if (wk26_ssl.keygen_init(context) > 0
            && wk26_ssl.set_ec_paramgen_curve_nid(context, 716) > 0
            && wk26_ssl.keygen(context, &pkey) > 0 && pkey) {
            size_t publicLength = sizeof(buffer);
            if (wk26_ssl.get_octet_string_param(pkey, "pub", buffer, sizeof(buffer), &publicLength) > 0
                && publicLength == 133 && buffer[0] == 4) {
                void *privateParameter = NULL;
                if (wk26_ssl.get_bn_param(pkey, "priv", &privateParameter) > 0 && privateParameter
                    && wk26_ssl.bn_bn2binpad && wk26_ssl.bn_bn2binpad(privateParameter, buffer + 133, 66) == 66) {
                    void *publicObject = NULL;
                    void *privateObject = NULL;
                    int publicResult = wk26_ssl.ec_cryptor_import_key(0, buffer, 133, 0, &publicObject);
                    int privateResult = publicResult == 0
                        ? wk26_ssl.ec_cryptor_import_key(0, buffer, 199, 1, &privateObject)
                        : -4304;
                    if (publicResult == 0 && privateResult == 0 && publicObject && privateObject) {
                        *publicKey = publicObject;
                        *privateKey = privateObject;
                        status = 0;
                    } else {
                        if (publicObject)
                            wk26_ssl.ec_cryptor_release(publicObject);
                        if (privateObject)
                            wk26_ssl.ec_cryptor_release(privateObject);
                    }
                }
                if (privateParameter)
                    wk26_ssl.bn_clear_free(privateParameter);
            }
        }
        memset(buffer, 0, sizeof(buffer));
        if (pkey)
            wk26_ssl.pkey_free(pkey);
        wk26_ssl.context_free(context);
        return status;
    }
    if (wk26_ssl.ec_cryptor_generate_pair)
        return wk26_ssl.ec_cryptor_generate_pair(keysize, publicKey, privateKey);
    return -4305;
}

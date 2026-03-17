module VaultPass.Crypto
  ( deriveKey
  , encryptBytes
  , decryptBytes
  , generateSalt
  , toBase64
  , fromBase64
  ) where

import           Crypto.Cipher.AES (AES256)
import           Crypto.Cipher.Types
                   (BlockCipher(..), Cipher(..), IV, makeIV, cipherInit,
                    cbcEncrypt, cbcDecrypt)
import           Crypto.Error (CryptoFailable(..))
import           Crypto.KDF.PBKDF2 (Parameters(..), fastPBKDF2_SHA256)
import           Crypto.Random (getRandomBytes)

import qualified Data.ByteArray as BA
import qualified Data.ByteString as BS
import qualified Data.ByteString.Base64 as B64


-- ----------------------------------------------------------
-- Constants
-- ----------------------------------------------------------

pbkdf2Iterations :: Int
pbkdf2Iterations = 100000

keyLen :: Int
keyLen = 32

aesBlockSize :: Int
aesBlockSize = 16


-- ----------------------------------------------------------
-- Key derivation
-- ----------------------------------------------------------

deriveKey :: BS.ByteString -> BS.ByteString -> BS.ByteString
deriveKey masterPwd salt =
  fastPBKDF2_SHA256
    (Parameters pbkdf2Iterations keyLen)
    masterPwd
    salt


-- ----------------------------------------------------------
-- PKCS#7 padding
-- ----------------------------------------------------------

pkcs7Pad :: BS.ByteString -> BS.ByteString
pkcs7Pad bs =
  let padLen = aesBlockSize - (BS.length bs `mod` aesBlockSize)
      padding = BS.replicate padLen (fromIntegral padLen)
  in bs <> padding


pkcs7Unpad :: BS.ByteString -> Maybe BS.ByteString
pkcs7Unpad bs
  | BS.null bs = Nothing
  | otherwise =
      let padLen = fromIntegral (BS.last bs)
      in if padLen == 0 || padLen > aesBlockSize
            then Nothing
            else
              let (body, pad) = BS.splitAt (BS.length bs - padLen) bs
              in if BS.all (== fromIntegral padLen) pad
                    then Just body
                    else Nothing


-- ----------------------------------------------------------
-- Cipher initialization
-- ----------------------------------------------------------

initCipher :: BS.ByteString -> AES256
initCipher key =
  case cipherInit key of
    CryptoPassed c -> c
    CryptoFailed e -> error ("Cipher initialization failed: " ++ show e)


initIV :: BS.ByteString -> Maybe (IV AES256)
initIV = makeIV


-- ----------------------------------------------------------
-- Encryption
-- ----------------------------------------------------------

encryptBytes
  :: BS.ByteString
  -> BS.ByteString
  -> IO (BS.ByteString, BS.ByteString)

encryptBytes key plaintext = do
  ivBytes <- getRandomBytes aesBlockSize

  let cipher = initCipher key
      padded = pkcs7Pad plaintext

  case initIV ivBytes of
    Nothing -> error "Failed to create IV"
    Just iv ->
      let ciphertext = cbcEncrypt cipher iv padded
      in return (ivBytes, BA.convert ciphertext)


-- ----------------------------------------------------------
-- Decryption
-- ----------------------------------------------------------

decryptBytes
  :: BS.ByteString
  -> BS.ByteString
  -> BS.ByteString
  -> Either String BS.ByteString

decryptBytes key ivBytes ciphertext =
  case initIV ivBytes of
    Nothing -> Left "Invalid IV length"
    Just iv ->
      let cipher = initCipher key
          decrypted = cbcDecrypt cipher iv ciphertext
          raw = BA.convert decrypted :: BS.ByteString
      in case pkcs7Unpad raw of
           Nothing -> Left "Invalid padding (wrong password?)"
           Just plain -> Right plain


-- ----------------------------------------------------------
-- Salt generation
-- ----------------------------------------------------------

generateSalt :: IO BS.ByteString
generateSalt = getRandomBytes aesBlockSize


-- ----------------------------------------------------------
-- Base64 helpers
-- ----------------------------------------------------------

toBase64 :: BS.ByteString -> BS.ByteString
toBase64 = B64.encode


fromBase64 :: BS.ByteString -> Either String BS.ByteString
fromBase64 = B64.decode
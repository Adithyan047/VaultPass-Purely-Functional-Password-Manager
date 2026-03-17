module VaultPass.Storage
  ( loadVault
  , saveVault
  , vaultExists
  , defaultVaultPath
  ) where

import           Control.Exception        (try, SomeException)
import           Data.Aeson               (encode, eitherDecodeStrict)
import qualified Data.ByteString          as BS
import qualified Data.ByteString.Lazy     as BL
import qualified Data.Text                as T
import qualified Data.Text.Encoding       as TE
import           System.Directory         (doesFileExist, getHomeDirectory,
                                           createDirectoryIfMissing)
import           System.FilePath          ((</>))

import           VaultPass.Crypto
import           VaultPass.Types


-- ----------------------------------------------------------
-- Vault file location
-- ----------------------------------------------------------

defaultVaultPath :: IO FilePath
defaultVaultPath = do
  home <- getHomeDirectory
  let dir = home </> ".vaultpass"
  createDirectoryIfMissing True dir
  return (dir </> "vault.json")


vaultExists :: FilePath -> IO Bool
vaultExists = doesFileExist


-- ----------------------------------------------------------
-- Loading vault
-- ----------------------------------------------------------

loadVault
  :: FilePath
  -> BS.ByteString
  -> IO (Either VaultError Vault)

loadVault path masterPwd = do
  exists <- doesFileExist path

  if not exists
    then return (Right [])
    else do
      result <- try (BS.readFile path)
                :: IO (Either SomeException BS.ByteString)

      case result of
        Left err ->
          return . Left . IOError' . T.pack $ show err

        Right raw ->
          return (parseAndDecrypt raw masterPwd)


-- ----------------------------------------------------------
-- Parse + decrypt
-- ----------------------------------------------------------

parseAndDecrypt
  :: BS.ByteString
  -> BS.ByteString
  -> Either VaultError Vault

parseAndDecrypt raw masterPwd = do

  vf <- case eitherDecodeStrict raw of
          Left e  -> Left (ParseError (T.pack e))
          Right v -> Right (v :: VaultFile)

  salt <- decodeB64 "salt"       (TE.encodeUtf8 (vfSalt vf))
  iv   <- decodeB64 "iv"         (TE.encodeUtf8 (vfIV vf))
  ct   <- decodeB64 "ciphertext" (TE.encodeUtf8 (vfCipher vf))

  let key = deriveKey masterPwd salt

  plaintext <- case decryptBytes key iv ct of
                 Left e  -> Left (DecryptionError (T.pack e))
                 Right b -> Right b

  case eitherDecodeStrict plaintext of
    Left e      -> Left (ParseError (T.pack e))
    Right vault -> Right vault

  where
    decodeB64 label b64 =
      case fromBase64 b64 of
        Left e  -> Left (ParseError (T.pack label <> T.pack ": " <> T.pack e))
        Right v -> Right v


-- ----------------------------------------------------------
-- Saving vault
-- ----------------------------------------------------------

saveVault
  :: FilePath
  -> BS.ByteString
  -> Vault
  -> IO (Either VaultError ())

saveVault path masterPwd vault = do

  salt <- generateSalt
  let key = deriveKey masterPwd salt

  let plaintext = BL.toStrict (encode vault)

  (iv, ciphertext) <- encryptBytes key plaintext

  let vf = VaultFile
        { vfSalt   = TE.decodeUtf8 (toBase64 salt)
        , vfIV     = TE.decodeUtf8 (toBase64 iv)
        , vfCipher = TE.decodeUtf8 (toBase64 ciphertext)
        }

  let fileBytes = BL.toStrict (encode vf)

  result <- try (BS.writeFile path fileBytes)
            :: IO (Either SomeException ())

  case result of
    Left err ->
      return . Left . IOError' . T.pack $ show err

    Right _  ->
      return (Right ())
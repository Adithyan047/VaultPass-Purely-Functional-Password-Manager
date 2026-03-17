module VaultPass.Vault
  ( findEntry
  , listEntries
  , entryExists
  , addEntry
  , updateEntry
  , deleteEntry
  , emptyVault
  , makeEntry
  ) where

import           Data.List    (find)
import           Data.Text    (Text)
import qualified Data.Text    as T

import           VaultPass.Types


-- ----------------------------------------------------------
-- Construction
-- ----------------------------------------------------------

emptyVault :: Vault
emptyVault = []

makeEntry
  :: Text
  -> Text
  -> Text
  -> Text
  -> Either VaultError VaultEntry

makeEntry svc usr pwd ntf
  | T.null (T.strip svc) = Left (ParseError (T.pack "Service name cannot be empty"))
  | T.null (T.strip usr) = Left (ParseError (T.pack "Username cannot be empty"))
  | T.null (T.strip pwd) = Left (ParseError (T.pack "Password cannot be empty"))
  | otherwise            = Right (VaultEntry svc usr pwd ntf)


-- ----------------------------------------------------------
-- Queries
-- ----------------------------------------------------------

findEntry :: Text -> Vault -> Maybe VaultEntry
findEntry svc =
  find (\e -> T.toLower (service e) == T.toLower svc)


listEntries :: Vault -> Vault
listEntries = foldr insertSorted []
  where
    insertSorted e [] = [e]
    insertSorted e (x:xs)
      | T.toLower (service e) <= T.toLower (service x) = e : x : xs
      | otherwise                                      = x : insertSorted e xs


entryExists :: Text -> Vault -> Bool
entryExists svc vault =
  case findEntry svc vault of
    Just _  -> True
    Nothing -> False


-- ----------------------------------------------------------
-- Modifications
-- ----------------------------------------------------------

addEntry :: VaultEntry -> Vault -> Either VaultError Vault
addEntry entry vault
  | entryExists (service entry) vault =
      Left (DuplicateEntry (service entry))
  | otherwise =
      Right (entry : vault)


updateEntry :: VaultEntry -> Vault -> Either VaultError Vault
updateEntry entry vault
  | not (entryExists (service entry) vault) =
      Left (EntryNotFound (service entry))
  | otherwise =
      Right (map replace vault)
  where
    replace e
      | T.toLower (service e) == T.toLower (service entry) = entry
      | otherwise                                          = e


deleteEntry :: Text -> Vault -> Either VaultError Vault
deleteEntry svc vault
  | not (entryExists svc vault) =
      Left (EntryNotFound svc)
  | otherwise =
      Right (filter (\e -> T.toLower (service e) /= T.toLower svc) vault)
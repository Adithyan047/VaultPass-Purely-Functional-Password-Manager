{-# LANGUAGE DeriveGeneric #-}

module VaultPass.Types
  ( VaultEntry (..)
  , Vault
  , VaultFile (..)
  , VaultError (..)
  , Command (..)
  ) where

import           Data.Aeson   (FromJSON, ToJSON)
import           Data.Text    (Text)
import           GHC.Generics (Generic)

-- ---------------------------------------------------------------------------
-- A single credential entry stored in the vault
-- ---------------------------------------------------------------------------

data VaultEntry = VaultEntry
  { service  :: Text
  , username :: Text
  , password :: Text
  , notes    :: Text
  } deriving (Show, Eq, Generic)

instance FromJSON VaultEntry
instance ToJSON   VaultEntry

-- ---------------------------------------------------------------------------
-- The vault is an immutable list of entries
-- ---------------------------------------------------------------------------

type Vault = [VaultEntry]

-- ---------------------------------------------------------------------------
-- On-disk encrypted vault representation
-- ---------------------------------------------------------------------------

data VaultFile = VaultFile
  { vfSalt   :: Text
  , vfIV     :: Text
  , vfCipher :: Text
  } deriving (Show, Eq, Generic)

instance FromJSON VaultFile
instance ToJSON   VaultFile

-- ---------------------------------------------------------------------------
-- Errors
-- ---------------------------------------------------------------------------

data VaultError
  = DecryptionError Text
  | ParseError Text
  | VaultNotFound Text
  | EntryNotFound Text
  | DuplicateEntry Text
  | IOError' Text
  deriving (Show, Eq)

-- ---------------------------------------------------------------------------
-- CLI Commands
-- ---------------------------------------------------------------------------

data Command
  = CmdAdd Text Text Text Text
  | CmdGet Text
  | CmdList
  | CmdDelete Text
  | CmdUpdate Text Text Text Text
  | CmdChangePassword
  | CmdHelp
  | CmdQuit
  | CmdUnknown Text
  deriving (Show, Eq)
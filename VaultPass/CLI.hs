{-# LANGUAGE OverloadedStrings #-}
-- | VaultPass.CLI
--   Command-line interface: input parsing and interactive REPL.
--
--   The REPL loop is implemented as a tail-recursive IO action.
--   Command parsing is a pure function.
--   Side effects (print, read password, load/save vault) are
--   confined to this module.

module VaultPass.CLI
  ( runApp
  , parseCommand
  , renderEntry
  , renderError
  ) where

import           Control.Monad            (when)
import qualified Data.Text                as T
import qualified Data.Text.IO             as TIO
import qualified Data.ByteString.Char8    as BSC
import           System.IO                (hSetEcho, stdin, hFlush, stdout,
                                           hSetBuffering, BufferMode (..))
import           System.Exit              (exitSuccess)

import           VaultPass.Types
import           VaultPass.Vault
import           VaultPass.Storage

-- ---------------------------------------------------------------------------
-- Entry point
-- ---------------------------------------------------------------------------

-- | Main application entry point.
--   1. Ask for the vault file path (or use default).
--   2. Ask for the master password (hidden input).
--   3. Load or create the vault.
--   4. Start the interactive REPL.
runApp :: IO ()
runApp = do
  hSetBuffering stdout NoBuffering
  printBanner
  path <- defaultVaultPath
  masterPwd <- askMasterPassword
  result <- loadVault path (BSC.pack masterPwd)
  case result of
    Left (DecryptionError msg) -> do
      TIO.putStrLn $ "\n[ERROR] Wrong master password or corrupted vault: " <> msg
    Left (IOError' msg) -> do
      TIO.putStrLn $ "\n[ERROR] Could not read vault file: " <> msg
    Left err -> do
      TIO.putStrLn $ "\n[ERROR] " <> T.pack (show err)
    Right vault -> do
      let count = length vault
      if count == 0
        then TIO.putStrLn "\nNew vault created. No entries yet."
        else TIO.putStrLn $ "\nVault loaded. " <> T.pack (show count) <> " entr"
               <> (if count == 1 then "y" else "ies") <> " found."
      printHelp
      repl path (BSC.pack masterPwd) vault

-- ---------------------------------------------------------------------------
-- REPL
-- ---------------------------------------------------------------------------

-- | Interactive REPL loop.
--   Each iteration reads a command, executes it (possibly updating the vault),
--   then recurses with the new vault state.
repl :: FilePath -> BSC.ByteString -> Vault -> IO ()
repl path masterPwd vault = do
  TIO.putStr "\nvaultpass> "
  hFlush stdout
  line <- TIO.getLine
  let cmd = parseCommand line
  executeCommand path masterPwd vault cmd

-- | Dispatch a parsed command, produce output, and continue (or exit).
executeCommand :: FilePath -> BSC.ByteString -> Vault -> Command -> IO ()
executeCommand path masterPwd vault cmd = case cmd of

  CmdAdd svc usr pwd ntf ->
    case makeEntry svc usr pwd ntf of
      Left err -> do
        TIO.putStrLn (renderError err)
        repl path masterPwd vault
      Right entry ->
        case addEntry entry vault of
          Left err -> do
            TIO.putStrLn (renderError err)
            repl path masterPwd vault
          Right newVault -> do
            saveResult <- saveVault path masterPwd newVault
            case saveResult of
              Left err -> TIO.putStrLn (renderError err)
              Right _  -> TIO.putStrLn $ "[OK] Entry added for: " <> svc
            repl path masterPwd newVault

  CmdGet svc ->
    case findEntry svc vault of
      Nothing    -> TIO.putStrLn $ "[NOT FOUND] No entry for: " <> svc
      Just entry -> TIO.putStr (renderEntry entry)
    >> repl path masterPwd vault

  CmdList -> do
    let sorted = listEntries vault
    if null sorted
      then TIO.putStrLn "[INFO] Vault is empty."
      else do
        TIO.putStrLn "\n--- Stored Services ---"
        mapM_ (TIO.putStrLn . renderSummary) (zip [1..] sorted)
        TIO.putStrLn "-----------------------"
    repl path masterPwd vault

  CmdDelete svc ->
    case deleteEntry svc vault of
      Left err -> do
        TIO.putStrLn (renderError err)
        repl path masterPwd vault
      Right newVault -> do
        saveResult <- saveVault path masterPwd newVault
        case saveResult of
          Left err -> TIO.putStrLn (renderError err)
          Right _  -> TIO.putStrLn $ "[OK] Entry deleted: " <> svc
        repl path masterPwd newVault

  CmdUpdate svc usr pwd ntf ->
    case makeEntry svc usr pwd ntf of
      Left err -> do
        TIO.putStrLn (renderError err)
        repl path masterPwd vault
      Right entry ->
        case updateEntry entry vault of
          Left err -> do
            TIO.putStrLn (renderError err)
            repl path masterPwd vault
          Right newVault -> do
            saveResult <- saveVault path masterPwd newVault
            case saveResult of
              Left err -> TIO.putStrLn (renderError err)
              Right _  -> TIO.putStrLn $ "[OK] Entry updated: " <> svc
            repl path masterPwd newVault

  CmdHelp -> do
    printHelp
    repl path masterPwd vault

  CmdChangePassword -> do
    TIO.putStrLn "\n[Change Master Password]"
    TIO.putStr "Enter current master password: "
    hFlush stdout
    hSetEcho stdin False
    currentPwd <- getLine
    hSetEcho stdin True
    TIO.putStrLn ""
    if BSC.pack currentPwd /= masterPwd
      then do
        TIO.putStrLn "[ERROR] Current password is incorrect. Password not changed."
        repl path masterPwd vault
      else do
        TIO.putStr "Enter new master password: "
        hFlush stdout
        hSetEcho stdin False
        newPwd1 <- getLine
        hSetEcho stdin True
        TIO.putStrLn ""
        TIO.putStr "Confirm new master password: "
        hFlush stdout
        hSetEcho stdin False
        newPwd2 <- getLine
        hSetEcho stdin True
        TIO.putStrLn ""
        if newPwd1 /= newPwd2
          then do
            TIO.putStrLn "[ERROR] Passwords do not match. Password not changed."
            repl path masterPwd vault
          else if null newPwd1
            then do
              TIO.putStrLn "[ERROR] New password cannot be empty. Password not changed."
              repl path masterPwd vault
            else do
              let newMasterPwd = BSC.pack newPwd1
              saveResult <- saveVault path newMasterPwd vault
              case saveResult of
                Left err -> do
                  TIO.putStrLn (renderError err)
                  repl path masterPwd vault
                Right _ -> do
                  TIO.putStrLn "[OK] Master password changed successfully!"
                  repl path newMasterPwd vault

  CmdQuit -> do
    TIO.putStrLn "\nVault locked. Goodbye."
    exitSuccess

  CmdUnknown input -> do
    TIO.putStrLn $ "[ERROR] Unknown command: " <> input <> ". Type 'help' for usage."
    repl path masterPwd vault

-- ---------------------------------------------------------------------------
-- Command parser (pure)
-- ---------------------------------------------------------------------------

-- | Parse a line of user input into a Command.
--   This is a pure function — it only pattern-matches on Text.
parseCommand :: T.Text -> Command
parseCommand input =
  case T.words (T.strip input) of
    ("add"    : svc : usr : pwd : rest) ->
      CmdAdd svc usr pwd (T.unwords rest)
    ["get",    svc]            -> CmdGet    svc
    ["delete", svc]            -> CmdDelete svc
    ["del",    svc]            -> CmdDelete svc
    ("update" : svc : usr : pwd : rest) ->
      CmdUpdate svc usr pwd (T.unwords rest)
    ["list"]                   -> CmdList
    ["ls"]                     -> CmdList
    ["changepassword"]         -> CmdChangePassword
    ["changepwd"]              -> CmdChangePassword
    ["cpwd"]                   -> CmdChangePassword
    ["help"]                   -> CmdHelp
    ["h"]                      -> CmdHelp
    ["quit"]                   -> CmdQuit
    ["exit"]                   -> CmdQuit
    ["q"]                      -> CmdQuit
    []                         -> CmdHelp
    (other : _)                -> CmdUnknown other

-- ---------------------------------------------------------------------------
-- Rendering helpers (pure)
-- ---------------------------------------------------------------------------

-- | Format a VaultEntry for display.
renderEntry :: VaultEntry -> T.Text
renderEntry e = T.unlines
  [ ""
  , "  Service  : " <> service  e
  , "  Username : " <> username e
  , "  Password : " <> password e
  , "  Notes    : " <> (if T.null (notes e) then "(none)" else notes e)
  , ""
  ]

-- | Compact one-line summary for the list command.
renderSummary :: (Int, VaultEntry) -> T.Text
renderSummary (n, e) =
  T.pack (show n) <> ". " <> padRight 20 (service e) <> "  " <> username e
  where
    padRight w t = t <> T.replicate (max 0 (w - T.length t)) " "

-- | Human-readable error message.
renderError :: VaultError -> T.Text
renderError err = case err of
  DecryptionError msg  -> "[ERROR] Decryption failed: " <> msg
  ParseError      msg  -> "[ERROR] Parse error: "       <> msg
  VaultNotFound   msg  -> "[ERROR] Vault not found: "   <> msg
  EntryNotFound   svc  -> "[ERROR] No entry for service: " <> svc
  DuplicateEntry  svc  -> "[ERROR] Entry already exists for: " <> svc
  IOError'        msg  -> "[ERROR] I/O error: "         <> msg

-- ---------------------------------------------------------------------------
-- UI helpers
-- ---------------------------------------------------------------------------

-- | Print the VaultPass banner.
printBanner :: IO ()
printBanner = TIO.putStrLn . T.unlines $
  [ ""
  , "  ██╗   ██╗ █████╗ ██╗   ██╗██╗  ████████╗██████╗  █████╗ ███████╗███████╗"
  , "  ██║   ██║██╔══██╗██║   ██║██║  ╚══██╔══╝██╔══██╗██╔══██╗██╔════╝██╔════╝"
  , "  ██║   ██║███████║██║   ██║██║     ██║   ██████╔╝███████║███████╗███████╗ "
  , "  ╚██╗ ██╔╝██╔══██║██║   ██║██║     ██║   ██╔═══╝ ██╔══██║╚════██║╚════██║"
  , "   ╚████╔╝ ██║  ██║╚██████╔╝███████╗██║   ██║     ██║  ██║███████║███████║"
  , "    ╚═══╝  ╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚═╝   ╚═╝     ╚═╝  ╚═╝╚══════╝╚══════╝"
  , ""
  , "  Purely Functional Password Manager  |  AES-256-CBC  |  Haskell"
  , ""
  ]

-- | Print usage instructions.
printHelp :: IO ()
printHelp = TIO.putStrLn . T.unlines $
  [ ""
  , "  Commands:"
  , "    add <service> <username> <password> [notes]  -- Add a new entry"
  , "    get <service>                                -- Retrieve an entry"
  , "    list  (or ls)                               -- List all services"
  , "    update <service> <username> <password> [notes] -- Update entry"
  , "    delete <service>  (or del)                  -- Delete an entry"
  , "    changepassword  (or changepwd, cpwd)        -- Change master password"
  , "    help  (or h)                                -- Show this help"
  , "    quit  (or exit, q)                          -- Lock & exit"
  , ""
  ]

-- | Read master password without echoing characters.
askMasterPassword :: IO String
askMasterPassword = do
  TIO.putStr "Enter master password: "
  hFlush stdout
  hSetEcho stdin False
  pwd <- getLine
  hSetEcho stdin True
  TIO.putStrLn ""
  return pwd

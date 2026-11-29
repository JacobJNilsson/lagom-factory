-- sfy starts and resumes every Claude session on this machine. Rex must
-- never resume one on its own, so this removes Rex's Claude resume rule.
-- machine/install.sh links this file to ~/.config/rex/lagom.lua and makes
-- init.lua load it with require("lagom").
rex.set("resume.trust.claude", false)

class Nakama < Formula
  desc "Run a crew of coding agents in herdr or Rex tabs, one git worktree each"
  homepage "https://github.com/anuress/nakama"
  url "https://github.com/anuress/nakama/archive/refs/tags/v0.1.17.tar.gz"
  sha256 "6953c1074a6d2f68842f7e43e2ff5c2cb40cf1950f943fb73033dd69c9cd90bd"
  license "MIT"
  head "https://github.com/anuress/nakama.git", branch: "master"

  depends_on "worktrunk"

  def install
    # nakama finds its roles/ relative to bin/nakama, so keep the tree together in libexec.
    libexec.install "bin", "roles", "skills", "install.sh"
    bin.install_symlink libexec/"bin/nakama"
  end

  def caveats
    <<~EOS
      nakama needs one terminal it can drive:
        brew install herdr                 # herdr TUI
        brew install --cask herdr-app      # Herdr app
        brew install --cask rex-app        # Rex

      Link the skills into your agents (pi, Claude Code):
        #{opt_libexec}/install.sh --skills-only

      On the herdr TUI, each agent CLI also needs herdr's integration:
        herdr integration install pi
        herdr integration install claude

      Before `brew uninstall nakama`, remove the links:
        #{opt_libexec}/install.sh --uninstall --skills-only
    EOS
  end

  test do
    assert_match(/^nakama \d/, shell_output("#{bin}/nakama --version"))
    assert_match "builder", shell_output("#{bin}/nakama roles")
  end
end

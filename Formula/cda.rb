# Homebrew formula for `cda`, tapped straight from the releases repository:
#
#   brew tap skerjie/cda https://github.com/skerjie/Concurrency-Debt-Auditor-Releases
#   brew install skerjie/cda/cda
#
# scripts/release.sh fills in both sha256 values on each release.
class Cda < Formula
  desc "Audit and track your Swift 6 concurrency migration"
  homepage "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases"
  version "0.5.0"
  license :cannot_represent  # proprietary, free up to 3 developers: see LICENSE

  on_macos do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.5.0/cda-macos.tar.gz"
    sha256 "1c175f31985afa169acf3b4e653745775989358f39d25dc884dbd160c09e8bcc"
  end

  on_linux do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.5.0/cda-linux.tar.gz"
    sha256 "dd91cab7ae4f49dff38bbab099f662fa1f7e8b12b62e1d5fee2f7b44ab299d5f"
  end

  def install
    bin.install "cda"
  end

  # `cda --version` prints the bare version, so match on that rather than the
  # formula name. The scan proves the binary actually runs — on Linux a build
  # without --static-swift-stdlib installs fine and then can't start.
  test do
    assert_match version.to_s, shell_output("#{bin}/cda --version")

    (testpath/"A.swift").write("final class Cache: @unchecked Sendable {}\n")
    assert_match "unchecked-sendable", shell_output("#{bin}/cda scan #{testpath}")
  end
end

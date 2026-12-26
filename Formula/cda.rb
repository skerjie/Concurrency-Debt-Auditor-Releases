# Homebrew formula for `cda`, tapped straight from the releases repository:
#
#   brew tap skerjie/cda https://github.com/skerjie/Concurrency-Debt-Auditor-Releases
#   brew install skerjie/cda/cda
#
# scripts/release.sh fills in both sha256 values on each release.
class Cda < Formula
  desc "Audit and track your Swift 6 concurrency migration"
  homepage "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases"
  version "0.4.3"
  license :cannot_represent  # proprietary, free up to 3 developers: see LICENSE

  on_macos do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.4.3/cda-macos.tar.gz"
    sha256 "dd0bc9dea3d7fd97c35e6b3442a3cf6d9a5aa7b9460c93dc1c8d8d88c29b17b7"
  end

  on_linux do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.4.3/cda-linux.tar.gz"
    sha256 "52b67bc3f847da0f3c160ae8f5d6026c6016a497870bae4cbcefa8a8a2bba447"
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

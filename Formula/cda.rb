# Homebrew formula for `cda`, tapped straight from the releases repository:
#
#   brew tap skerjie/cda https://github.com/skerjie/Concurrency-Debt-Auditor-Releases
#   brew install skerjie/cda/cda
#
# scripts/release.sh fills in both sha256 values on each release.
class Cda < Formula
  desc "Audit and track your Swift 6 concurrency migration"
  homepage "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases"
  version "0.3.0"
  license :cannot_represent  # proprietary, free up to 3 developers: see LICENSE

  on_macos do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.3.0/cda-macos.tar.gz"
    sha256 "1cad0bcb19a16eed40b4a54acb06ec0c283d6dc79a649c1d8dfd9b2b24f2e2d4"
  end

  on_linux do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.3.0/cda-linux.tar.gz"
    sha256 "36077089a27b653e34231b3d7e144c5752d10c84f07d172d65d4c5ab48726862"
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

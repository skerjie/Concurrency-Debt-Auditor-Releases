# Homebrew formula for `cda`, tapped straight from the releases repository:
#
#   brew tap skerjie/cda https://github.com/skerjie/Concurrency-Debt-Auditor-Releases
#   brew install skerjie/cda/cda
#
# scripts/release.sh fills in both sha256 values on each release.
class Cda < Formula
  desc "Audit and track your Swift 6 concurrency migration"
  homepage "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases"
  version "0.4.2"
  license :cannot_represent  # proprietary, free up to 3 developers: see LICENSE

  on_macos do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.4.2/cda-macos.tar.gz"
    sha256 "797089fa949b55674567590d30bbcca6b9ee71aa8d9508f7f45231d06552d1b1"
  end

  on_linux do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.4.2/cda-linux.tar.gz"
    sha256 "453c98a1dbfb67750b1a450fb92815e970459b5d66a092bda47d783e0af29ba5"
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

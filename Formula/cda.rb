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
    sha256 "d6dddd0e4b6c3d60c60c24e7429ec2f21fe16703e52e18ec28bbb4061a5c1d5c"
  end

  on_linux do
    url "https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/download/v0.3.0/cda-linux.tar.gz"
    sha256 "5eb91e7d6bba17db40da08251393aeb4dbd0e2df3c9a525df174e1e404a49118"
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

# /// script
# dependencies = ["remotezip"]
# ///
import sys
from pathlib import Path

from remotezip import RemoteZip

ROOMS = ["RVB2014_type1_rir_smallroom1_near_angla", "RVB2014_type1_rir_mediumroom1_near_angla", "RVB2014_type1_rir_largeroom1_near_angla",
         "RVB2014_type1_rir_mediumroom2_far_angla", "RWCP_type1_rir_cirline_jr1_imp080", "RWCP_type1_rir_cirline_e2b_imp090"]
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
with RemoteZip("https://www.openslr.org/resources/28/rirs_noises.zip") as archive:
    for room in ROOMS:
        (out / f"{room}.wav").write_bytes(archive.read(f"RIRS_NOISES/real_rirs_isotropic_noises/{room}.wav"))

#!/usr/bin/env python3
"""Text summary of result directories of src/adc_char.py (no report, no LaTeX).

  char_summary.py <char_dir> [<char_dir> ...] [--json out.json]

For each directory: the static transfer (static.json: LSB, gain and offset error, DNL/INL, binary
bit weights, the ENOB of a quantized sine through the transition levels) and every sine record
(sine_*.json: SINAD, ENOB, SFDR, THD). Uses the analysis of make_sim_report.py.
"""
import glob
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sim_report as R  # noqa: E402


def summarize(d):
    out = {"dir": os.path.basename(os.path.normpath(d))}
    r = None
    st = os.path.join(d, "static.json")
    if os.path.exists(st):
        s = json.load(open(st))
        r = R.analyze_static(s)
        w = R.bit_weights(r)
        out["static"] = {
            "vdd": s.get("vdd"), "lsb_mV": 1e3 * r["lsb"], "gain_err_pct": 100 * r["gain_err"],
            "offset_lsb": r["offset_lsb"], "dnl_max": float(np.abs(r["dnl"]).max()),
            "inl_max": float(np.abs(r["inl"]).max()), "inl_rms": float(np.sqrt(np.mean(r["inl"] ** 2))),
            "missing": r["missing"], "weight_err_pct": [100 * (w[b] / (1 << b) - 1) for b in range(R.NBITS)],
            "enob_static": R.static_enob(r)[1], "resolution_lsb": r["resolution"] / r["lsb"]}
    out["sine"] = []
    for f in sorted(glob.glob(os.path.join(d, "sine_*.json")) + glob.glob(os.path.join(d, "sinefe_*.json")),
                    key=lambda f: json.load(open(f))["freq"]):
        a = R.analyze_sine(json.load(open(f)), r)
        out["sine"].append({"name": os.path.basename(f)[:-5], "freq_kHz": a["freq"] / 1e3, "sinad": a["sinad"],
                            "enob": a["enob"], "sfdr": a["sfdr"], "thd": a["thd"],
                            "enob_static": a.get("enob_static")})
    return out


def show(o):
    print("==", o["dir"])
    s = o.get("static")
    if s:
        print("  static: LSB %.2f mV (gain %+.1f %%), offset %+.2f LSB, DNL max %.3f, INL max %.3f rms %.3f LSB, "
              "missing codes %s, static ENOB %.2f (resolution %.3f LSB)" % (
                  s["lsb_mV"], s["gain_err_pct"], s["offset_lsb"], s["dnl_max"], s["inl_max"], s["inl_rms"],
                  s["missing"] or "none", s["enob_static"], s["resolution_lsb"]))
        print("  bit weight error (%%, bit0..): %s" % " ".join("%+.1f" % e for e in s["weight_err_pct"]))
    for x in o["sine"]:
        print("  %-12s %7.1f kHz  SINAD %5.2f dB  ENOB %.2f  SFDR %5.1f dB  THD %6.1f dB%s" % (
            x["name"], x["freq_kHz"], x["sinad"], x["enob"], x["sfdr"], x["thd"],
            "  (static ENOB %.2f)" % x["enob_static"] if x["enob_static"] is not None else ""))


def main():
    args = sys.argv[1:]
    js = None
    if "--json" in args:
        i = args.index("--json")
        js = args[i + 1]
        del args[i:i + 2]
    res = [summarize(d) for d in args]
    for o in res:
        show(o)
    if js:
        json.dump(res, open(js, "w"), indent=1)


if __name__ == "__main__":
    main()

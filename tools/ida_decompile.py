# decompile every function of the current idb into IDA_DUMP_OUT
import os

import ida_auto
import ida_hexrays
import ida_name
import ida_pro
import idautils

ida_auto.auto_wait()
out_path = os.environ["IDA_DUMP_OUT"]
with open(out_path, "w") as out:
    for ea in idautils.Functions():
        name = ida_name.get_name(ea)
        try:
            text = ida_hexrays.decompile(ea)
        except Exception as exc:
            out.write("/* %s @ %08x FAILED %s */\n\n" % (name, ea, exc))
            continue
        out.write("/* %s @ %08x */\n%s\n\n" % (name, ea, text))
ida_pro.qexit(0)

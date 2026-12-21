# Prints the QR rows used in source/SetupScreen.mc (29 modules a side, one
# number per row, leftmost module = highest bit). Needs: pip install segno
import segno
URL="https://mactep-1.github.io/my-teams/setup.html"
m=segno.make(URL,error="l",micro=False,boost_error=False).matrix
print(",\n".join("        "+", ".join("0x%08x"%int("".join(str(int(bool(b))) for b in r),2) for r in m[i:i+4]) for i in range(0,len(m),4)))

import sys
from autochess_tools.bots.report import load,paired
for r in sys.argv[1:]: print("##",r); paired(load(r))

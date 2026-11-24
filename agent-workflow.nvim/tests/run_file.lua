local passed = require('harness').run_file(arg[1])
os.exit(passed and 0 or 1)

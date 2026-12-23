<!-- TODO: Change this file's name for easier user on the terminal uf "input.txt" -->
### Introduction: Inputs and Outputs of the Main Program Executable
The file `input.txt` contains all essential information required for the
successful execution of the `scan.sh` script:
```bash
./scan.sh
```
Pass `-r` (or `--remove`) to delete every file already in the parameters files
and log files directories before the new ones are generated, and `-h` (or
`--help`) to print the usage message.

This guide explains the purpose of each line in input.txt, detailing the
required entries and the correct input format.

In brief, the `scan.sh` script prepares both the inputs and outputs for the main
program executable, which is designed to run multiple times with varying
parameter values.

More specifically, each **qpb** main program executable run requires a parameters
file that includes a complete list of input parameter values, and a binary file
with gauge link values based on the specific gauge theory and lattice size. Upon
execution, the program outputs calculated results and, for an "invert" or the
"kernel-modes" program, an additional binary file with the inversion solution or
the kernel eigenmodes, respectively. Due to the high
computational demand, it is recommended to run this program on a computing
cluster, which may involve additional input parameters such as SLURM sbatch
options and a path for the job log file. Together, these are considered inputs
and outputs for the main program executable, and all values or paths can be
viewed as "parameters" for execution.

### Main Program Types
The setup is selected by two properties of the main program's directory path,
both extracted automatically by `setup.sh` and `scan.sh`:
1. The **method**: "Bare", or one of the overlap operator methods "Chebyshev",
   "KL", "Neuberger", "Zolotarev".
2. The **main program type**, set by a directory below `mainprogs` named
   exactly:
   - `invert`: the "invert" main programs, which write a solution binary file.
   - `eigens`: the "eigens" main programs, which estimate the extreme
     eigenvalues with a Lanczos eigensolver.
   - `kernel-modes`: the "kernel-modes" main program, which stores the low
     eigenmodes of the overlap kernel in a binary file. It has no method, see
     below.
   - anything else is the "generic" type, e.g. `sign-squared-violation`.

Together they choose the empty parameters file
`parameters_files/<method>[_<type>]_empty_parameters_file.ini` (no suffix for
the "generic" type), e.g. `KL_eigens_empty_parameters_file.ini`, and the list
of iterable parameters. Currently, "eigens" empty parameters files exist for
"Bare" and "KL"; the iterable parameters lists of all five methods are already
defined, so a new "eigens" main program only needs its empty parameters file.

The "kernel-modes" main program computes the eigenmodes of lowest |lambda| of
the overlap kernel X = gamma5 (D - rho), which depends neither on the mass nor on
the method. It thus has a single empty parameters file,
`Kernel_modes_empty_parameters_file.ini`, and its own list of iterable
parameters, without `NUMBER_OF_VECTORS` and `BARE_MASS`, which it does not use.
So the same parameter may have a different index than in the other main programs:
always consult the list in `input.txt`. Besides the configuration label, the APE
smearing, `CLOVER_TERM_COEFFICIENT`, and `RHO_VALUE`, the list includes:
- `NUMBER_OF_MODES` (default `64`): the number of modes stored. A main program
  loading the file can use any smaller number of them; the "KL" ones
  (overlap-kl-pfrac) deflate at most 64.
- `KERNEL_MODES_EPSILON` (default `1e-8`): the upper bound of
  ||X v - lambda v|| / |lambda| for every mode; it must be below 1.
- `KERNEL_MODES_LANCZOS_MAX_VECTORS` (default `1024`): the cap on the Lanczos
  vectors, all of which are kept in memory; it must be at least
  `NUMBER_OF_MODES + 1`. The program stops without storing any modes if it
  reaches the cap.

The last two bounds are checked by the program, not by `scan.sh`. A mode takes
192 bytes per lattice site, e.g. 127 MB on a 48x24^3 lattice, both in the file
and, in double precision, for each Lanczos vector in memory.

The "eigens" main programs add two iterable parameters, controlling the
Lanczos eigensolver:
- `EIGENSOLVER_EPSILON` (default `1e-4`): the convergence tolerance on the
  relative change of the extreme Ritz values.
- `EIGENSOLVER_MAX_ITERATIONS` (default `1000`): the maximum number of Lanczos
  iterations.

These are distinct from `LANCZOS_EPSILON` (default `1e-6`) and
`LANCZOS_MAX_ITERATIONS` (default `1000`), which belong to the Lanczos internal
to the Chebyshev and Zolotarev operators, and to the Lanczos that builds the
deflation subspace of the "KL" generic and invert main programs.

The "KL" generic and invert main programs (overlap-kl-pfrac) and the
"Zolotarev" generic and invert main programs deflate the low modes of the sign
function, controlled by the following iterable parameters. For "KL" they follow
the other "KL"-specific ones (the "KL" eigens main program does not use them);
for "Zolotarev" they sit right after `LANCZOS_MAX_ITERATIONS`:
- `LANCZOS_EPSILON`, `LANCZOS_MAX_ITERATIONS`: see above. The "KL" programs
  read "Lanczos max iters" but do not use it; the "Zolotarev" programs use it
  to cap the extreme-eigenvalue Lanczos run when `DEFLATION_K` is `0`.
- `DEFLATION_LANCZOS_MAX_VECTORS` (default `256`): the cap on the deflation
  Lanczos, all of whose vectors are kept in memory.
- `DEFLATION_K` (default `0`, i.e. deflation off): the number of low modes of
  X^2 deflated; assign a positive integer to activate deflation.

The "KL" generic and invert main programs can also load these modes from the
files of the "kernel-modes" main program instead of building them with
Lanczos, and the "Zolotarev" runners are ready for when qpb lets these load
them too; see "Loading stored kernel modes" below.

The "KL" invert main program also adds, after all its other iterable
parameters:
- `PRECONDITIONER_SCALING_FACTOR` (default `1.0`): mu of both preconditioner
  levels; `SCALING_FACTOR` remains mu of the outer operator, the one inverted.
  Setting or varying it enables preconditioning, like the other preconditioner
  parameters.

The "KL" and "Zolotarev" invert main programs then end with:
- `NUMBER_OF_SPINORS` (default `12`, the full propagator): in propagator mode,
  solve only the first N of the 12 spin-colour point sources, ordered
  spin-major (s = spin*3 + colour). It must be an integer in `[1, 12]`, which
  `scan.sh` checks. Like any iterable parameter it can be kept constant or
  varied, e.g. over the range 1 to 12.

The programs themselves require `DEFLATION_K` in `[0, 64]` and, when `DEFLATION_K`
is positive, `DEFLATION_LANCZOS_MAX_VECTORS` in `[DEFLATION_K + 1, 1024]`;
these bounds are not checked by `scan.sh`.

The "Zolotarev" main programs have no scaling factor, so `SCALING_FACTOR` is
not among their iterable parameters.

In summary, the sections of `input.txt` include:
1. **Environment Variables** – General paths and directories.
2. **Parameter Specification** – Lists of parameters to be used in the qpb
   program, separated into fixed (non-iterable) and variable (iterable)
   categories.
3. **SLURM Options** – Scheduling details for SLURM-based execution,
   facilitating efficient use of cluster resources.

############################ ENVIRONMENT VARIABLES #############################
The paths to files and directories related to the main program executable itself
and its inputs and outputs.

First, you need to set the relative path of the main program's executable. An
attempt is made by the "setup.sh" script to guess the name of the this
executable file. For example:
```
MAIN_PROGRAM_EXECUTABLE=../sign_squared_violation
```
Next come the paths related to the inputs of the main program's executable.
`_params.ini_` is the template (empty) parameters file, chosen specifically for
the specific main program. It will be used for the constructions of the
individual parameters files for each execution of the main program. This line
requires that you set the relative path of the template. Note however that
`_params.ini_` is placed intensionally in the current directory by `setup.sh`.
```
EMPTY_PARAMETERS_FILE_PATH=./_params.ini_
```
Next, you should set the relative path for the directory (existing already or
not) for the generated individual parameters files by `scan.sh`.
```
PARAMETERS_FILES_DIRECTORY=./params_files
```
And finishing with the inputs, you need to set the full path of the preferred
gauge links configuration files directory. For example:
```
GAUGE_LINKS_CONFIGURATIONS_DIRECTORY="/nvme/h/cy22sg1/scratch/Nf0/Nf0_b6p20_L24T48-APE"
```
For the outputs, the relative path of the log files directory (existing or not)
is necessary. Again, these are actually the output files of the Slurm job, but
still they will catch the output of the executable itself. For example:
```
LOG_FILES_DIRECTORY=./log_files
```
Lastly, for "invert" main programs only, a path for storing the solution binary
files is needed. For example:
```
BINARY_INVERT_SOLUTION_FILES_DIRECTORY="/nvme/h/cy22sg1/scratch/invert_solutions_files"
```
Similarly, for the "kernel-modes" main program, the parent directory of the
binary modes files, which must already exist. The modes files are placed in a
subdirectory of it named after the kernel, which `scan.sh` creates and prints;
see below. The same line is an optional input of the main programs that can
load these files; see "Loading stored kernel modes" below. For example:
```
BINARY_KERNEL_MODES_FILES_DIRECTORY="/nvme/h/cy22sg1/scratch/kernel_modes_files"
```
The modes files are meant to be kept, and to be loaded by other main programs,
so they are not named like the other output files. Instead, each is named after
its gauge links configuration file, comes with a description file, and is
placed in a subdirectory named after its kernel:
```
Standard_rho1_cSW0_APEiters0_BCt1_shiftsAuto/
    modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200.dat   # the modes, by qpb
    modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200.txt   # their description
```
Hence the following rules:
- **Only the configuration varies.** `VARYING_PARAMETERS_INDICES_LIST` must
  contain only the index of `GAUGE_LINKS_CONFIGURATION_LABEL`, e.g. `(0)` with
  `INNER_LOOP_VARYING_PARAMETER_SET_OF_VALUES="[1 1000 1]"` for every
  configuration. Every other parameter is constant in a scan.
- **One subdirectory per kernel.** The modes depend on the kernel X too: the
  kernel operator type, `RHO_VALUE`, `CLOVER_TERM_COEFFICIENT`, the APE smearing
  (`APE_ALPHA` only when `APE_ITERATIONS` is positive), the BC in time, and the
  gauge shifts. `scan.sh` names the subdirectory after all of them, in this
  order, with decimal points written `p`, and creates it if it does not exist;
  e.g. `Standard_rho1_cSW0_APEiters0_BCt1_shiftsAuto`, or
  `Brillouin_rho1p5_cSW1_APEiters10_APEalpha0p72_BCt1_shifts0-0-0-0`. With
  `GAUGE_SHIFTS="auto"` the shifts differ from configuration to configuration,
  so the name holds the rule rather than the shifts themselves. Numbers are
  normalized first, so `rho` set to `1` or `1.0` gives the same subdirectory.
  As a safeguard, before submitting any job `scan.sh` also compares the kernel
  of the scan with that of every modes file already in the subdirectory, or
  still being computed into it, and stops at the first difference.
  Configurations of different ensembles may share a subdirectory, provided
  their configuration filenames differ.
- **Existing modes files are never replaced.** The job of a configuration is
  skipped, with a warning, if its modes file exists, also if it holds fewer
  modes, or less accurate ones, than requested now; delete it first to compute
  it anew. Running the same scan again thus computes only the missing modes
  files. A job still queued or running is skipped too, so it is not submitted
  twice, while a job that ended without writing its modes file is submitted
  again.

A modes file is complete as soon as it exists: qpb writes it under the
temporary name `<name>.dat.tmp` and renames it only when complete.

The description file is written by `scan.sh` when the job is submitted, so it
exists before the modes file. It holds `KEY=VALUE` lines, with the names of the
runner's parameters, for scripts that need to match modes files to
configurations and kernels; read them, do not source them. Numbers are
normalized, e.g. `rho` set to `1.0` is written `RHO_VALUE=1`, so that equal
values are equal strings. For example:
```
# Description of the kernel modes file '...', written by QPB-runner's scan.sh when its job was submitted.
KERNEL_MODES_FILE=modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200.dat
GAUGE_LINKS_CONFIGURATION_LABEL=0024200
QCD_BETA_VALUE=6.20
GAUGE_LINKS_CONFIGURATION_FILE=/nvme/h/cy22sg1/scratch/Nf0/Nf0_b6p20_L24T48-APE/conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200
CONF_FORMAT=raw_32
LATTICE_DIMENSIONS=48 24 24 24
KERNEL_OPERATOR_TYPE=Standard
RHO_VALUE=1
CLOVER_TERM_COEFFICIENT=0
CONF_SMEARING_TYPE=APE
APE_ITERATIONS=0
APE_ALPHA=0.72
BC_IN_TIME=1
GAUGE_SHIFTS_RULE=auto
GAUGE_SHIFTS=26 9 15 14
NUMBER_OF_MODES=64
KERNEL_MODES_EPSILON=1e-08
KERNEL_MODES_LANCZOS_MAX_VECTORS=1024
SLURM_JOB_ID=1234567
SUBMISSION_DATE=2026-12-22 13:00:00
PARAMETERS_FILE=/.../kernel-modes/runner/params_files/params_Standard_config0024200.ini
MAIN_PROGRAM_EXECUTABLE=/.../qpb/mainprogs/kernel-modes/kernel-modes
```
`GAUGE_SHIFTS` holds the shifts actually used, also with the rule "auto". A
main program can load these modes only with the same kernel, the same shifts
included, and with `Deflation k` at most `NUMBER_OF_MODES`; qpb itself stops if
the modes do not belong to the kernel of the run. Since the subdirectory name
follows from the kernel, a script can find the modes file of a job of another
main program from its kernel and configuration alone (see
`kernel_modes_directory_name` in `library/kernel_modes.sh`), and then check the
description file.

The parameters files and log files of the jobs are named like those of the
other main programs, from the parameters requested to be printed.

#### Loading stored kernel modes
The "KL", "Zolotarev", "Chebyshev" and "Neuberger" generic and invert main
programs build the same kernel X as the "kernel-modes" main program, from the
same parameters, so their runners can give them its modes files to load:
- the "KL" ones (overlap-kl-pfrac) load them instead of building the
  `DEFLATION_K` lowest modes with Lanczos;
- the "Zolotarev", "Chebyshev" and "Neuberger" ones do not read them yet: qpb
  ignores the "Kernel modes file" line until they are adjusted to read it. Their
  runners are ready for that: "Zolotarev" deflates like "KL", and is checked
  like it, while "Chebyshev" and "Neuberger" do not deflate, so it is not yet
  known how they will use the modes.

Their `input.txt` has, among the inputs, the same line, here optional: set it to
the **same parent directory** as in the "kernel-modes" runner, not to a kernel
subdirectory:
```
BINARY_KERNEL_MODES_FILES_DIRECTORY="/nvme/h/cy22sg1/scratch/kernel_modes_files"
```
Left empty, nothing changes: the "Kernel modes file" line is removed from the
parameters files, and the programs build their modes, if any, as before. Set,
for each job, unless its `DEFLATION_K` is 0, `scan.sh`:
1. reads the kernel of the job (kernel operator type, `RHO_VALUE`,
   `CLOVER_TERM_COEFFICIENT`, APE smearing, BC in time, gauge shifts rule) from
   its parameters file, and names the kernel subdirectory exactly as the
   "kernel-modes" runner does. So a scan varying `RHO_VALUE`, for instance,
   finds the modes of each value in its own subdirectory;
2. writes `<parent>/<kernel subdirectory>/modes_<configuration file name>.dat`
   on the "Kernel modes file" line of the job;
3. skips the job, with a warning, and removes its parameters file, if:
   - the modes file does not exist, or is still being computed;
   - it has no description file;
   - its description has another kernel, other gauge shifts, or other lattice
     dimensions than the job, which happens only if files were moved or
     edited by hand;
   - it holds fewer modes than `DEFLATION_K` ("KL" and "Zolotarev" only).
4. only warns, and submits the job, if the stored `KERNEL_MODES_EPSILON` is
   larger than the square root of `SOLVER_INNER_EPSILON` ("KL" and "Zolotarev"
   only): the "KL" programs check, when they load the modes, that each of them
   is accurate enough, and stop the job otherwise.

The number of jobs skipped is printed at the end. Jobs with `DEFLATION_K` equal
to 0 load no modes, and have no "Kernel modes file" line. The "Chebyshev" and
"Neuberger" main programs have no `DEFLATION_K`, so each of their jobs looks up
its modes file, whatever the number and accuracy of the modes.

The gauge shifts must match too: modes computed with `GAUGE_SHIFTS="auto"`
serve only jobs with `GAUGE_SHIFTS="auto"`, which derive the same shifts for
the same configuration, and modes computed with fixed shifts only jobs with the
same fixed shifts. Note the different defaults: `"0 0 0 0"` for the
"kernel-modes" and "invert" main programs, `"14 7 6 2"` for the generic ones.

In the "KL" programs, with the modes loaded, `LANCZOS_EPSILON`,
`LANCZOS_MAX_ITERATIONS`, and `DEFLATION_LANCZOS_MAX_VECTORS` have no effect,
and the log of each job prints the "Kernel modes file" and the eigenvalue and
residual of each mode loaded. A qpb executable from a branch predating the
"Kernel modes file" key ignores it and runs Lanczos instead, printing no such
lines, and so do the older overlap-kl main programs, whose runners are "KL"
runners too. So do, for now, the "Zolotarev", "Chebyshev" and "Neuberger" main
programs: in their runners, setting `BINARY_KERNEL_MODES_FILES_DIRECTORY` only
makes `scan.sh` skip the jobs whose modes files are missing, so leave it empty
until qpb reads it there.

A runner set up before this feature has no "Kernel modes file" line in its
`_params.ini_`; `scan.sh` then stops if `BINARY_KERNEL_MODES_FILES_DIRECTORY` is
set. Run `./update.sh` in it first, which also resets `input.txt`.

########################### PARAMETERS SPECIFICATION ###########################

### Parameters Categories
So again, this BASH wrapper is designed to facilitate parameter scans for these
executables, focusing on a selected subset of these parameters. Let's brake them
down into categories for better communication. The full set of parameters needed
for the executable is split into two categories:
1. **Constant Parameters** – These parameters are unlikely to change during
   execution, although users can modify them in the template parameter files
   (not recommended).
2. **Modifiable Parameters** – These parameters can be adjusted by the user.

Within the modifiable parameters, there are two further categories:
- **Iterable Parameters** – Parameters whose values can vary during the
  execution of the `multiple_runs.sh` script. These are used for performing
  parameter scans.
- **Non-Iterable Parameters** – Parameters that are modifiable but remain fixed
  during the execution of `multiple_runs.sh`.

1. First, set the non-iterable parameters.
2. Then, decide which parameters from the iterable set will be varied during
   execution. You must specify at least one, but no more than three parameters
   to vary. These are referred to as the "varying parameters."
3. The remaining iterable parameters, whose values won't vary, are termed
   "constant iterable parameters."

The main program's executable requires a parameter file. This input file
provides the ability only certain parameters to be modified using this input
file, others are left constant and need an explicit modification of the empty
parameters file left to the discretion of the user. Among these modifiable
parameters from this input file, some parameters are "iterable," meaning they
can take multiple values across different executions of the "multiple_runs.sh"
script. Others are fixed, taking only a single value during each execution.
Following, an an overview, is a list of all the modifiable parameters
(regardless if they are accepted or not by the executable) split into two
groups "non-iterable" and "iterable" parameters.

The following lists allow the used to choose parameter by index and inspect its
default value:
```
# List of non-iterable parameters:
```
```
List of iterable parameters:
```

#### NON-ITERABLE PARAMETERS VALUES
Set values of non-iterable parameters NOTE: Parameters
OVERLAP_OPERATOR_METHOD, QCD_BETA_VALUE, LATTICE_DIMENSIONS have their values
set automatically using the "GAUGE_LINKS_CONFIGURATIONS_DIRECTORY" path. Only
KERNEL_OPERATOR_TYPE value needs to be set by the user, 

Choose *operator type* by setting for convenience any of the following:
- For "Standard" use: "Standard", "Stan", 0
- For "Brillouin" use: "Brillouin", "Bri", or 1
For example:
```
KERNEL_OPERATOR_TYPE_FLAG=0
```

#### GAUGE SHIFTS
The `GAUGE_SHIFTS` parameter sets the "Gauge shifts" line of the parameters
file: the translation applied to the gauge links configuration, given as four
integers in the same `T X Y Z` order as the `Dimensions` parameter. Each
component must satisfy `0 <= s_i < D_i`, where `D_i` is the corresponding
lattice dimension. The upper bound is exclusive because a shift is periodic: a
shift equal to a lattice dimension is the very same shift as no shift at all.

Like `OUTER_SOLVER` and `PRECONDITIONING`, this parameter is set directly and
is deliberately not part of the iterable parameters lists, so it carries no
index and it cannot be chosen as a varying parameter. Its default value is
`"0 0 0 0"` for the "invert" main programs and `"14 7 6 2"` for the rest, which
are the values that used to be hardcoded in the respective empty parameters
files. The "kernel-modes" main program shares the `"0 0 0 0"` default of the
"invert" ones: its modes are those of the shifted configuration, so another main
program can load them only if it uses the same shifts. For example:
```
GAUGE_SHIFTS="0 0 0 0"
```

Alternatively, set the parameter to `auto`:
```
GAUGE_SHIFTS="auto"
```
in which case the shifts are derived from the gauge links configuration label
of each run, by hashing it and reducing the result modulo each lattice
dimension. This is meant for translation averaging: with the point source kept
at the origin, giving every configuration a different, effectively random
translation decorrelates the source position across the ensemble.

The derivation is a pure function of the configuration label, so the same
configuration always receives the same shifts, no matter which other
configurations are present in the configurations directory, in which order they
are scanned, or when the run takes place. Two configurations of an ensemble may
happen to receive the same shifts; this is harmless, since what matters is that
the translation is decorrelated from the configuration, not that it is unique.

The shifts are not printed in the output filenames. The value actually used by
each job is recorded both in the parameters file of that job, which is kept in
the parameters files directory, and in the output log file of the main program.

#### CONFIGURATION FILE FORMAT
The `CONF_FORMAT` parameter sets the "Conf format" line of the parameters file:
the file format of the gauge links configurations inside
`GAUGE_LINKS_CONFIGURATIONS_DIRECTORY`. The accepted values are the ones qpb
accepts:
- `raw_32`: raw binary, single precision (the default).
- `raw_64`: raw binary, double precision.
- `ildg`: ILDG (LIME) files, e.g. MILC configurations converted to ILDG, or
  PLEGMA configurations.

The value is case-insensitive. Like `GAUGE_SHIFTS`, this parameter is set
directly and is not part of the iterable parameters lists, since all the
configurations of one directory share the same format. An input file that
leaves it unset falls back to `raw_32`, the value that used to be hardcoded in
the empty parameters files. For example:
```
CONF_FORMAT="ildg"
```

#### NON-ITERABLE PARAMETERS VALUES PRINTED IN OUTPUT FILENAMES
Next you need to choose which of the non-iterable parameters you want them to be
printed in the filename. It's suggested that OVERLAP_OPERATOR_METHOD and
KERNEL_OPERATOR_TYPE are printed at least; for "kernel-modes", which has no
method, only the latter is printed by default. Note, please, that non-iterable
parameters are printed first by default. For example:
```
LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED=(0 1)
```

#### VARYING ITERABLE PARAMETERS AND THEIR VALUES
Choose at least 1 but no more than 3 parameters that will have their values
varied in a range or a predefined set of values. State their index in the 
array right below.
NOTE: The stated indices in the array correspond (schematically) to the nested
loops as follows: (inner loop, outer loop, overall outer loop). Thus, only the
inner loop range or set of values is mandatory to be specified even with a 
single element.
For example:
```
VARYING_PARAMETERS_INDICES_LIST=(0 1)
```
Next select the range of values or predefined (explicit) set of values of each
of the nested loops. For an explicit set values use the array format. If a 
range of values is preferred, use then the a format: "[start end step]";
do not forget to use "" for the range format.
Inner loop values; mandatory to be filled, corresponds to 1st index
```
INNER_LOOP_VARYING_PARAMETER_SET_OF_VALUES="[1 5 1]"
```
Outer loop values; fill only if a 2nd index was stated; it's ignored if not
```
OUTER_LOOP_VARYING_PARAMETER_SET_OF_VALUES=
```
Overall outer loop values, only if a 3nd index was stated, ignored if not
```
OVERALL_OUTER_LOOP_VARYING_PARAMETER_SET_OF_VALUES=
```

For the gauge links configuration label (index 0), a range "[start end step]"
selects configurations by their 1-based position in the alphabetically sorted
listing of `GAUGE_LINKS_CONFIGURATIONS_DIRECTORY`, end included; e.g. "[1 5 2]"
selects the 1st, 3rd, and 5th files. If the range reaches beyond the last file,
it is cut at the last file with a warning, so that with 12 files "[1 20 1]"
selects all 12 of them; "[1 1000 1]" is thus a way to select every
configuration. A range that selects no files at all (e.g. one that starts beyond
the last file) stops `scan.sh` with an error.

#### CONSTANT ITERABLE PARAMETERS WITH VALUES DIFFERENT THAN THE DEFAULT ONES

Next you need to choose values for the (iterable) parameters you chose to keep
constant throughout the multiple execution of the main program. From the list of
the iterable parameters above simply chose that you wish to have their values
modify from the default ones, and state them inside the
"LIST_OF_UPDATED_CONSTANT_VALUES" array. Remember any parameters stated here
cannot be stated simultaneously below as varying parameters, namely acquiring
possibly a different value with every execution. That will cause an error. Set
constant values of several parameters different than their default ones,
irrespective whether they are to be printed or not NOTE: Format
"parameter=parameter_value" in a column; do not forget to use "". For example:
```
LIST_OF_UPDATED_CONSTANT_VALUES=(
    "NUMBER_OF_VECTORS=5"
    "GAUGE_LINKS_CONFIGURATION_LABEL=0024200"
    )
```

#### CONSTANT ITERABLE PARAMETERS VALUES PRINTED IN FILENAMES

Selected constant iterable parameters to be printed in output files names

Select the indices of parameters to be printed in the specified order. Use "()"
for an empty list. You cannot choose any of the already stated varying
parameters. Note, also that it doesn't make much sense to print both kappa and
bare mass values. For example:
```
LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED=(3 6)
```

#### OPTIONAL ADDITIONAL TEXT
Finally, there's the option to add manually a suffix to the output filenames. It
can be left empty if not necessary:
```
ADDITIONAL_TEXT_TO_BE_PRINTED=
```

################################# SLURM OPTIONS ################################
Options necessary for the successful submission of Slurm jobs on the cluster

Select partition for job. For example:
```
PARTITION_NAME="cpu"
```
Please note that the product of MPI_GEOMETRY equals the total number of cores
used for the job. For example:
```
MPI_GEOMETRY="2,2,2"
```
Please note that on cpu you can only use 1, 2, or 4 nodes. For example:
```
NUMBER_OF_NODES=1
```
Please note that on cpu maximum 16 for "cpu" and 32 for "p100". For
example:
```
NTASKS_PER_NODE=16
```
Please note that if reservation short is used then walltime is set automatically
to 1h. For example:
```
WALLTIME="01:00:00"
```

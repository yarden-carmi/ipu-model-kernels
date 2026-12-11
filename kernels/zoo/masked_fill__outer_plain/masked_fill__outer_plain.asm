{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro save(off, act='identity') -%}
    ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ q }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro reduce(tag, acc, end) %}
    SET LR2 CR0 ;;
{{ tag }}_loop:
{{ vec('LR2',cr.work,'CR1',acc,q,'; INC LR2 1') }}
    BLT.S LR2 {{ end }} {{ tag }}_loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    ADD LR7 LR10 LR10 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.coeff }} LR6 ;;
    INC LR6 1 ;;
{% endfor %}
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ;;
tile:
    # One reduction per lane.  Initialize with the always-valid bin column.
    SET LR4 {{ cr.bin_address }}.H ; SET LR5 {{ cr.bin_address }}.L ;;
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; {{ save('LR13') }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR7 ; SET LR2 CR0 ; SET LR3 LR1 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
prepare:
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; BGE.S LR1 LR15 add_appended ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR6 LR1 CR1 ;;
    BLT.S LR6 LR12 prepared ;;
add_appended:
    ADD LR6 LR12 LR2 ;;
{{ vec('LR6',cr.coeff,'CR1','ACC.ADD') }}
prepared:
    {{ save('LR2') }} ; ADD LR6 LR14 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; BGE.S LR1 LR15 keep_ready ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB ;;
keep_ready:
    {{ save('LR6','relu') }} ;;
    # For the max only, substitute the bin value for every masked element.
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT.CYCLIC LR6 {{ cr.work }} LR10 ;;
    LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; {{ save('LR2') }} ; ADD LR3 LR3 LR15 ;;
    INC LR2 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 next_col ;;
    INC LR4 1 ;;
next_col:
    BLT.S LR2 LR13 prepare ;;

    MULT.RC.VE LR7 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
{{ reduce('max','ACC.MAX','LR13') }}
    {{ save('LR8') }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR7 ; SET LR2 CR0 ;;
exp_loop:
    # Clamp max-x to nonnegative before using the negative-only exp2 LUT.
    MULT.RC.VE LR7 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; {{ save('LR9','relu') }} ;;
{{ vec('LR9',cr.work,'CR1','ACC.SUB.FIRST',q,'; ' ~ save('LR9','exp2')) }}
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR10 ; ADD LR6 LR14 LR2 ;;
    BEQ LR2 LR13 exp_bin ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; {{ save('LR2') }} ;;
    INC LR2 1 ; B exp_loop ;;
exp_bin:
    MULT.RC.VE LR10 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
{{ reduce('sum','ACC.ADD','LR13') }}
    {{ save('LR9') }} ; SET LR6 LR11 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR6 1 ; INC LR4 24 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR10 ;;
spline:
    MULT.RC.VE LR10 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; {{ save('LR9','relu') }} ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR7 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX ; {{ save('LR9') }} ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR7 ;;
    LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; {{ save('LR2') }} ; INC LR6 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR4 spline ;;
{{ vec('LR8',cr.work,'CR1','ACC.ADD.FIRST') }}
{{ reduce('log_sum','ACC.SUB','LR4') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

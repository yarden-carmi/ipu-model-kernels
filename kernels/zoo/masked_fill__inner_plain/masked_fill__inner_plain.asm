{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro shifted_exp(row) %}
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 {{ row }} {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'exp2') }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro bias_load(row, lane, acc) %}
    LD.MULT R0 {{ row }} {{ cr.in2 }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% endmacro %}
{% macro reduce(tag, acc) %}
    SET LR3 CR0 ;;
{{ tag }}_loop:
    LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} ; INC LR3 1 ;;
    BLT.S LR3 LR4 {{ tag }}_loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR13 LR15 ;;
    INC LR14 128 ;;
    ADD LR15 LR14 LR14 ;;
    SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    # The appended row is always eligible and supplies a safe masked substitute.
    # Biases use packed rows: the reduction index selects both row and lane.
    SET LR9 LR6 ; SET LR7 LR11 ;;
    INC.MODP2 LR7 CR0 7 ;;
    {{ bias_load('LR9','LR7','ACC.ADD.FIRST') }}
    {{ vec('LR1',cr.coeff,'CR1','ACC.ADD',q,save('LR11')) }}
    SET LR9 CR0 ; SET LR7 CR0 ;;
    SET LR3 CR0 ; SET LR2 LR1 ; SET LR8 LR12 ;;
    ADD LR4 LR11 CR1 ;;
    SET LR14 LR13 ; ADD LR13 LR1 CR1 ;;
prepare:
    # One vector spans 128 output columns at a single reduction index.
    BGE.S LR1 LR10 all_bin ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    # Boolean conversion is nonzero, including negative mask inputs.
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.MAX {{ save('LR5') }} ; ADD LR6 LR12 LR11 ;;
    INC LR6 193 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; ADD LR6 LR12 LR11 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB {{ save('LR4') }} ;;
    {{ vec('LR2',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L') }}
    BLT.S LR13 LR12 no_bin ;;
    B add_bin ;;
all_bin:
    ADD LR6 LR12 LR11 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST {{ save('LR4') }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
add_bin:
    {{ vec('LR8',cr.coeff,'CR1','ACC.ADD') }}
no_bin:
    # Use the appended score as a finite stand-in for masked lanes in the max.
    # The keep row also suppresses their exponential contribution below.
    {{ bias_load('LR9','LR7','ACC.ADD') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR15 ;;
    LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ; INC LR8 1 ; ADD LR2 LR2 LR10 ;;
    INC LR3 1 ; INC LR4 1 ; INC.MODP2 LR7 CR1 7 ;;
    BLT.S CR0 LR7 next_row ;;
    INC LR9 1 ;;
next_row:
    BLT.S LR3 LR11 prepare ;;
    SET LR2 LR9 ;; # Preserve the appended bias row across the reduction.

    {{ vec('LR11',cr.work,'CR1','ACC.ADD.FIRST') }}
    SET LR4 LR11 ;;
{{ reduce('max','ACC.MAX') }}
    # Keep the maximum above the log ramp workspace even for short reductions.
    SUB LR4 LR5 CR1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR4 ; SET LR3 CR0 ; SET LR7 LR14 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ; ADD LR13 LR11 CR1 ;;
exp_loop:
{{ shifted_exp('LR3') }}
    # The substitute must not contribute to the sum of exponentials.
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR13 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR3 LR11 exp_loop ;;
{{ shifted_exp('LR11') }}
{{ vec('LR5',cr.work,'CR1','ACC.ADD.FIRST') }}
    SET LR4 LR11 ;;
{{ reduce('sum','ACC.ADD') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR9 LR12 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR9 1 ; SET LR6 LR7 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR9 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 spline ;;
    SUB LR4 LR5 CR1 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    SET LR4 LR6 ;;
{{ reduce('log_sum','ACC.SUB') }}
    SET LR13 LR6 ; ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR6 LR2 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

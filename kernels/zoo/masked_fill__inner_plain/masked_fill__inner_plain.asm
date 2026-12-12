{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro gather_logits() %}
    # Keep the mask in its reduction-friendly layout; gather only the logits.
    # Each source row is read in place and contributes one output lane.
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; ADD LR13 LR7 LR9 ; SET LR6 CR0 ; ADD LR14 LR1 CR1 ;;
    BLT.S LR14 LR10 gather_full ;;
    SET LR14 CR0 ;;
    INC LR14 {{ x_tail }} ; B gather_start ;;
gather_full:
    SET LR14 CR0 ;;
    INC LR14 128 ;;
gather_start:
    DEC LR14 3 ; DEC LR6 1 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    BLT.S LR14 LR6 gather_last ;;
gather_lane:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.log2e }}.H ; INC LR6 1 ; INC LR13 {{ x_stride }} ; LD.MULT R0 LR13 {{ cr.in0 }} ; BLT.S LR6 LR14 gather_lane ;;
gather_last:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.log2e }}.H ; INC LR6 1 ;;
    ADD LR13 LR1 CR1 ;;
{% endmacro %}
{% macro shifted_exp(row) %}
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 {{ row }} {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'exp2') }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro bias_load(col_row, lane, acc, extra='') %}
    LD.MULT R0 {{ col_row }} {{ cr.in2 }} ;;
    MULT.RC.VE LR15 {{ lane }} 0 LR0 {{ d }} {{ iq }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro reduce(tag, acc) %}
    SET LR3 CR0 ;;
    LD.MULT R0 LR3 {{ cr.work }} ;;
    BEQ LR6 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ; BLT.S LR3 LR4 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR7 CR0 ;;
    INC LR14 128 ;;
    ADD LR15 LR14 LR14 ;;
    ADD LR6 LR5 CR1 ; ADD LR2 LR12 LR11 ; SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
{{ vec('LR2',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR6',iq)) }}
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR15 ;;
tile:
    # The appended column is always eligible for the maximum.
    SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{ last_bias }} ;;
    INC.MODP2 LR4 LR11 7 ;;
    {{ bias_load('LR6','LR4','ACC.ADD.FIRST','; LD.MULT R0 LR1 ' ~ cr.coeff) }}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR11') }} ; SET LR3 CR0 ; SET LR2 LR1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; ADD LR4 LR11 CR1 ;;
    ADD LR13 LR1 CR1 ;;
prepare:
    # Each loaded vector covers the same rows at one reduction column.
    BGE.S LR1 LR10 all_bin ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    {{ gather_logits() }}
    B bias ;;
all_bin:
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
    MULT.RC.VE LR15 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
bias:
    {{ bias_load('LR9','LR8','ACC.ADD') }}
    BLT.S LR13 LR12 no_bin ;;
    # Add the final row in its own lane, either on a shared or standalone tile.
    ADD LR6 LR12 LR3 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
no_bin:
    # Use the appended column as a max-safe substitute for masked logits.
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ; INC.MODP2 LR8 CR1 7 ; ADD LR2 LR2 LR10 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BNZ LR8 next_row ;;
    INC LR9 1 ;;
next_row:
    BLT.S LR3 LR11 prepare ;;

    {{ vec('LR11',cr.work,'CR1','ACC.ADD.FIRST') }}
    SUB LR6 LR11 CR1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('max','ACC.MAX') }}
    # Keep the maximum above the log ramp workspace even for short reductions.
    SUB LR4 LR5 CR1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR4 ; SET LR3 CR0 ; SET LR14 CR0 ;;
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
    SUB LR4 LR6 CR1 ;;
{{ reduce('sum','ACC.ADD') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR9 LR12 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR9 1 ; INC LR6 64 ;;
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
    DEC LR6 1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('log_sum','ACC.SUB') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    SET LR13 CR0 ;;
    INC LR13 {{ x_stride }} ;;
{% for i in range(7) %}
    ADD LR13 LR13 LR13 ;;
{% endfor %}
    ADD LR7 LR7 LR13 ; INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

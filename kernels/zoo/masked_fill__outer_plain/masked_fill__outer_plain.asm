{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro reduce(tag, acc, end) %}
    SET LR3 CR0 ;;
{{ tag }}_loop:
{{ vec('LR3',cr.work,'CR1',acc,q,'; INC LR3 1') }}
    BLT.S LR3 {{ end }} {{ tag }}_loop ;;
{% endmacro %}
{% macro horizontal(tag, agg) %}
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ; BEQ LR7 CR0 {{ tag }}_tail ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ agg }} LR0 {{ d }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} ; BLT.S LR4 LR5 {{ tag }}_loop ;;
{{ tag }}_tail:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ agg }} LR0 {{ cr.reduction_shape }}.L ;;
{% endmacro %}
{% macro pack(tag, offset, dest) %}
    SET LR3 CR0 ; SET LR6 {{ offset }} ; LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; BLT.S LR7 CR0 {{ tag }}_done ;;
{{ tag }}_loop:
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR4 {{ d }} ; SET LR4 LR3 ; INC LR3 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.work }} ; BLT.S LR3 LR7 {{ tag }}_loop ;;
{{ tag }}_done:
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR3 {{ d }} ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} {{ dest }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    ADD LR15 LR14 LR14 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.coeff }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    SET LR3 CR0 ; SUB LR7 LR10 CR1 ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR14 ;;
column:
    # Each input row is already a vector of reduction elements for this column.
    SET LR9 CR0 ; LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 64 ;;
{% if s1_broadcast == 'row' %}
    LD.MULT R0 LR1 {{ cr.in2 }} ; SET LR6 LR3 ;;
{% else %}
    SET LR6 {{ cr.reduction_shape }}.H ;;
    LD.MULT R0 LR6 {{ cr.in2 }} ;;
    SET LR6 LR8 ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR9') }} ; SET LR4 CR0 ; SET LR5 LR2 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR15 ;;
prepare:
    # Masked entries borrow the appended value for the max and contribute zero to the sum.
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 LR4 ;;
    INC LR6 32 ; BEQ LR2 LR13 bin ;;
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR6',q,'relu') }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B bias ;;
bin:
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ;;
    ADD LR6 LR12 LR4 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
bias:
{% if s1_broadcast == 'row' %}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR9') }} ;;
{% else %}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR9') }} ;;
{% endif %}
    SET LR6 LR4 ;;
    INC LR6 32 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR4') }} ; INC LR5 1 ;;
    INC LR4 1 ; BLT.S LR4 LR7 prepare ;;

    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ d }} ; SUB LR5 LR7 CR1 ;;
{{ horizontal('max','MAX') }}
    ADD LR6 LR14 LR3 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ; SET LR4 CR0 ;;
    LD.MULT R1 LR6 {{ cr.work }} ;;
exp_loop:
    MULT.EE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR9',q,'exp2') }} ; SET LR6 LR4 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ; INC LR6 32 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
    INC LR4 1 ; BLT.S LR4 LR7 exp_loop ;;
    MULT.EE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR15 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR9',q,'exp2') }} ;;
    LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ d }} ;;
{{ horizontal('sum','SUM') }}
    ADD LR6 LR15 LR3 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ;;
    INC LR3 1 ; BEQ LR2 LR13 packed ;;
    ADD LR2 LR2 LR10 ; BLT.S LR3 LR14 column ;;
packed:
    SET LR9 CR0 ; SUB LR7 LR3 CR1 ;;
    DEC LR7 1 ; INC LR9 66 ;;
{{ pack('pack_max','LR14','LR9') }}
    SET LR9 CR0 ;;
    INC LR9 64 ;;
{{ pack('pack_sum','LR15','LR9') }}
    SET LR5 LR9 ; SET LR9 LR11 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ; INC LR6 24 ;;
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
    SET LR4 CR0 ;;
    INC LR4 66 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
{{ reduce('log_sum','ACC.SUB','LR6') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

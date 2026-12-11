{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set u = q %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set xq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set act_out0 = act_out0 | default('identity') %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro reduce(tag, acc, fmt, count='LR11') %}
    LD.MULT R0 LR3 {{ cr.work }} ; SUB LR2 {{ count }} CR1 ;;
    BEQ LR2 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ; MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} ; BLT.S LR3 LR2 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; ADD LR5 LR11 LR11 ;;
    ADD LR6 LR5 CR1 ; ADD LR7 LR5 CR1 ; ADD LR8 LR5 CR1 ;;
    INC LR7 1 ; INC LR8 2 ; SET LR9 CR0 ;;
    ADD LR13 LR8 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 LR11 ;;
    LD.MULT R0 LR11 {{ cr.in2 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
{{ vec('LR1',cr.coeff,'CR1','ACC.ADD',q,save('LR13')) }}
prepare:
    BGE.S LR1 LR10 padded_tile ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST {{ save('LR5',u) }} ;;
    ADD LR14 LR12 LR11 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    INC LR14 39 ;;
    LD.MULT R0 LR14 {{ cr.coeff }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    DEC LR14 39 ;;
{{ vec('LR14',cr.coeff,'CR1','ACC.ADD',q,save('LR4',q,'relu')) }}
    ACTIVATE.QUANTIZE relu {{ d }} {{ xq }} {{ cr.work }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ xq }} ; ACC.ADD.FIRST {{ save('LR5') }} ;;
    B column_bias ;;
padded_tile:
    ADD LR14 LR12 LR11 ;;
{{ vec('LR14',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR4')) }}
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR5') }} ;;
column_bias:
    LD.MULT R0 LR3 {{ cr.in2 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; ADD LR14 LR1 CR1 ;;
    BLT.S LR14 LR12 center ;;
    ADD LR14 LR12 LR3 ;;
{{ vec('LR14',cr.coeff,'CR1','ACC.ADD') }}
center:
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
{{ vec('LR5',cr.work,'CR1','ACC.ADD',q,save('LR3')) }}
    ADD LR2 LR2 LR10 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 LR11 prepare ;;

    SET LR14 CR0 ;;
    INC LR14 128 ;;
{{ vec('LR13',cr.work,'CR1','ACC.ADD.FIRST',q,'; SET LR3 CR0') }}
{{ reduce('max', 'ACC.MAX', q) }}
    ADD LR2 LR13 CR1 ; ADD LR9 LR12 LR11 ; ADD LR15 LR14 LR14 ;;
    ACTIVATE.QUANTIZE relu6 {{ d }} {{ q }} {{ cr.work }} LR2 ; INC LR9 40 ;;
{{ vec('LR9',cr.coeff,'CR1','ACC.SUB',q,save('LR6',q,'relu')) }}
    SET LR3 CR0 ; SET LR4 LR11 ; LD.MULT.CYCLIC LR2 {{ cr.work }} LR15 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;;
{% macro shift() %}
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR15 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
{% endmacro %}
{{ shift() }}
{{ vec('LR13',cr.work,cr.log2e,'ACC.ADD',q,save('LR8',u,'exp2')) }}
exp_loop:
{{ shift() }}
{{ vec('LR3',cr.work,cr.log2e,'ACC.ADD',q,save('LR7',u,'exp2')) }}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ u }} ; ACC.ADD.FIRST {{ save('LR3',u) }} ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR11 exp_loop ;;

{{ vec('LR8',cr.work,'CR1','ACC.ADD.FIRST',u,'; SET LR3 CR0') }}
{{ reduce('sum', 'ACC.ADD', u) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR8 ; ADD LR9 LR12 LR11 ; SET LR3 CR0 ;;
    INC LR9 1 ;;
{% macro knot() %}
{{ vec('LR8',cr.work,'CR1','ACC.SUB.FIRST') }}
{{ vec('LR9',cr.coeff,'CR1','ACC.MAX',q,save('LR7') ~ ' ; INC LR9 1') }}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR9 1 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR15 CR0 ;;
    INC LR15 18 ;;
knot_loop:
{{ knot() }}
    BLT.S LR3 LR15 knot_loop ;;
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 1 ;;
{{ vec('LR9',cr.coeff,'CR1','ACC.ADD',q,'; SET LR3 CR0') }}
{{ reduce('log', 'ACC.SUB', q, 'LR15') }}
{{ vec('LR6',cr.work,'CR1','ACC.ADD') }}
    ADD LR2 LR13 CR1 ;;
{{ vec('LR2',cr.work,'CR1','ACC.ADD') }}
    ADD LR15 LR1 CR1 ;;
    BGE.S LR15 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set u = cr.sq_qf ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set act_out0 = act_out0 | default('identity') %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro reduce(tag, acc, fmt) %}
    LD.MULT R0 LR3 {{ cr.work }} ; SUB LR15 LR11 CR1 ;;
    BEQ LR15 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ; MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} ; BLT.S LR3 LR15 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; ADD LR5 LR11 LR11 ;;
    ADD LR6 LR5 CR1 ; ADD LR7 LR5 CR1 ; ADD LR8 LR5 CR1 ;;
    INC LR7 1 ; INC LR8 2 ; SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    SET LR2 LR1 ; SET LR3 CR0 ; ADD LR9 LR12 LR11 ;;
    SET LR4 LR11 ;;
prepare:
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST {{ save('LR5',u) }} ;;
{{ vec('LR9',cr.coeff,'CR1','ACC.ADD.FIRST') }}
{{ vec('LR5',cr.work,cr.gate_scale,'ACC.SUB',u,save('LR4',u,'relu')) }}
    ACTIVATE.QUANTIZE relu {{ d }} {{ q }} {{ cr.work }} LR7 ;;
{{ vec('LR2',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L','; ADD LR9 LR12 LR3') }}
{{ vec('LR9',cr.coeff,'CR1','ACC.ADD') }}
{{ vec('LR1',cr.coeff,'CR1','ACC.SUB',q,save('LR5')) }}
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ; ADD LR9 LR12 LR11 ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    ADD LR2 LR2 LR10 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 LR11 prepare ;;

{{ vec('LR1',cr.coeff,'CR0','ACC.ADD.FIRST',q,'; SET LR3 CR0') }}
{{ reduce('max', 'ACC.MAX', q) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ; SET LR3 CR0 ; SET LR4 LR11 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST {{ save('LR8',u,'exp2') }} ;;
exp_loop:
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ;;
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
{% for i in range(18) %}
{{ knot() }}
{% endfor %}
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 1 ;;
{{ vec('LR9',cr.coeff,'CR1','ACC.ADD',q,'; SET LR3 CR0') }}
{% for i in range(18) %}
{{ vec('LR3',cr.work,'CR1','ACC.SUB',q,'; INC LR3 1') }}
{% endfor %}
{{ vec('LR6',cr.work,'CR1','ACC.ADD') }}
{{ vec('LR1',cr.coeff,'CR1','ACC.ADD',q,'; ACTIVATE.QUANTIZE ' ~ act_out0 ~ ' ' ~ d ~ ' ' ~ oq ~ ' ' ~ cr.out0 ~ ' LR1') }}
    INC LR1 1 ;;
    BLT.S LR1 LR10 tile ;;
    LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;

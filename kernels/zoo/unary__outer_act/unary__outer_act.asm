{% macro product(control='', next='') %}
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; INC LR1 1 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.zero_bias }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ; LD.MULT R0 LR12 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.baseline }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {{ control }} {{ next }} ;;
{% endmacro %}

{% macro segment(tag, n) %}
    SET LR2 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    INC LR6 {{ n - 1 }} ;;
{{ tag }}:
    MULT.EE LR2 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ;;
    MULT.EE LR2 {{ cr.bias_prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR12 {{ cr.recip }} ; ADD LR8 LR12 CR1 ; INC LR12 2 ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ; DEC LR12 2 ; LD.MULT R0 LR12 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for c in range(out0_d1 // 128) %}
    {{ product(' ; INC LR2 1 ; BLT.S LR2 LR6 ' ~ tag if loop.last else '', ' ; LD.MULT R0 LR3 ' ~ cr.in1 if loop.last else ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
{% endfor %}
    INC LR3 1 ;;
{% endmacro %}

{% macro group(tag, items) %}
{% set count = items * in1_d3 %}
{% if count >= 128 %}
    SET LR13 CR0 ; SET LR4 CR0 ;;
    INC LR4 {{ count // 128 - 1 }} ;;
{{ tag }}_rows:
    {{ segment(tag ~ '_full', 128) }}
    INC LR13 1 ; BLT.S LR13 LR4 {{ tag }}_rows ;;
{% endif %}
{% if count % 128 %}
    {{ segment(tag ~ '_tail', count % 128) }}
{% endif %}
{% set skip = (9 * in1_d3 + 127) // 128 - (count + 127) // 128 %}
{% if skip %}
    INC LR3 {{ skip }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; SET LR12 CR1 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1{% if loop.first %} ; DEC LR7 1{% endif %} ;;
{% endfor %}
    SET LR0 CR0 ; SET LR10 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR8 CR1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ; INC LR8 2 ;;
    DEC LR8 2 ;;
    LD.MULT R0 LR8 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
batch:
{% if in1_d2 >= 9 %}
    SET LR9 CR0 ;;
packed:
    {{ group('packed', 9) }}
    INC LR9 1 ; BLT.S LR9 LR14 packed ;;
{% endif %}
{% if in1_d2 % 9 %}
    {{ group('partial', in1_d2 % 9) }}
{% endif %}
    INC LR10 1 ; BLT.S LR10 LR15 batch ;;
    HALT ;;

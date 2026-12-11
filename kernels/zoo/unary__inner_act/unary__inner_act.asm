{% macro product(ds, next=true, control='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR3 {{ cr.negative_max }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX
    ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {{ control }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 {% if loop.first %}; INC LR3 128{% endif %} ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR1 CR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1
    {% if loop.last %}; MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
{% if out0_d1 % 128 == 0 or chunks == 1 %}
    {% set count = chunks * out0_d0 %}
    {% if count <= 32 %}
        {% for i in range(count) %}
            {{ product(cr.tail, not loop.last, '; HALT' if loop.last else '') }}
        {% endfor %}
    {% else %}
stream:
    {{ product(cr.tail, true, '; BLT.S LR1 LR14 stream') }}
    {{ product(cr.tail, false, '; HALT') }}
    {% endif %}
{% else %}
row:
    SET LR2 CR0 ;;
    {% if chunks <= 32 %}
        {% for i in range(chunks - 1) %}{{ product(cr.full) }}{% endfor %}
    {% else %}
chunk:
    {{ product(cr.full, true, '; INC LR2 1 ; BLT.S LR2 LR15 chunk') }}
    {% endif %}
    BEQ LR1 LR14 final ;;
    {{ product(cr.tail, true, '; B row') }}
final:
    {{ product(cr.tail, false, '; HALT') }}
{% endif %}

    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% macro lut(base) %}
    {% for offset in ['LR0', 'LR4', 'LR5', 'LR6', 'LR7'] %}
    LD.LUT {{ loop.index0 }} {{ base }} {{ offset }} ;;
    {% endfor %}
{% endmacro %}
    INC LR7 4 ; INC LR8 128 ; INC LR9 129 ;;
    {{ lut(cr.lut_exp2) }}
    {# A zero code in a nonzero-scale row differs from the tiny value decoded
       for an all-zero row. Scale before staging to preserve that distinction. #}
    MULT.EE LR0 {{ cr.cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; INC LR10 1 ;;
    MULT.EE LR0 {{ cr.cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.H {{ cr.qf_in1 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ;;
    MULT.EE LR8 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.MAX.FIRST LR10 {{ cr.full }}.H ; ACTIVATE.QUANTIZE exp2 {{ cr.pair }}.H {{ cr.qf_in1 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ;;
    MULT.EE LR8 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR9 {{ cr.pair }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.MAX.FIRST LR10 {{ cr.full }}.H ; ACTIVATE.QUANTIZE identity {{ cr.pair }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR7 ;;
    {# The second gate covers both zero and the decoded all-zero sentinel.
       Lane 1 anchors the quantization scale so a cleared gate stays zero. #}
    MULT.EE LR0 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.H {{ cr.qf_in1 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ;;
    MULT.EE LR8 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.MAX.FIRST LR10 {{ cr.full }}.H ; ACTIVATE.QUANTIZE exp2 {{ cr.pair }}.H {{ cr.qf_in1 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ;;
    {{ lut(cr.lut_reciprocal) }}
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    MULT.EE LR8 {{ cr.cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR9 {{ cr.cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.MAX.FIRST LR10 {{ cr.full }}.H ; ACTIVATE.QUANTIZE identity {{ cr.pair }}.H {{ cr.qf_out0 }}.L {{ cr.s0 }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ; DEC LR1 1 ; ADD LR11 LR8 LR8 ;;
    LD.MULT R0 LR7 {{ cr.s0 }} ; ADD LR9 LR11 LR8 ; ADD LR15 LR11 LR8 ;;
{% macro row(ds, prefetch) %}
    {# For the tiny-denominator path, clip each sign before applying the
       large scale. The bias cancels the all-zero sentinel of an empty side. #}
    MULT.RC.VE LR14 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR10 {{ cr.bias }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR5 ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST {% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR15 ; INC LR2 1 {% endif %} ;;
    MULT.EE LR10 {{ cr.bias }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR6 ; LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR8 ;;
    MULT.RC.VE LR8 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.s0 }} LR11 ;;
    MULT.RC.VE LR11 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.s0 }} {% if prefetch %} ; SUB LR14 LR9 LR14 ; SUB LR15 LR9 LR15 {% endif %} ;;
    MULT.RC.VE {{ 'LR15' if prefetch else 'LR14' }} LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if prefetch %} ; LD.MULT R0 LR7 {{ cr.s0 }} {% endif %}
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full, i + 1 < rows) }} ;;
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ;;
    DEC LR12 1 ;;
{% if out0_d1 % 128 %}
    INC LR3 {{ chunks }} ;;
{% endif %}
next_row:
{% if out0_d1 % 128 %}
    INC LR13 1 ;;
    BEQ LR13 LR3 tail_row ;;
{% endif %}
    {{ row(cr.full, true) }} ; BLT.S LR2 LR12 next_row ;;
{% if out0_d1 % 128 %}
    B last_row ;;
tail_row:
    {{ row(cr.tail, true) }} ; BLT.S LR2 LR12 reset_tail ;;
    B last_row ;;
reset_tail:
    SET LR13 CR0 ; B next_row ;;
last_row:
{% endif %}
    {{ row(cr.tail, false) }} ;;
{% endif %}
    HALT ;;

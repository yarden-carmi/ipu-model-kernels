{% macro lut(offset) %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR10 {{ offset }} {% if i %}; INC {{ offset }} 1 {% endif %} ;;
{% endfor %}
{% endmacro %}
    INC LR4 4 ; INC LR5 5 ; INC LR3 128 ;;
    {{ lut('LR6') }}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR5 ;;
    {{ lut('LR13') }}
    # Scale the denominator before reciprocal; restore the exponent after multiplying.
    MULT.EE LR0 {{ cr.base_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ; LD.MULT R1 LR5 {{ cr.s0 }} ;;
    LD.MULT R0 LR4 {{ cr.s0 }} ; INC LR7 1 ; INC LR8 2 ;;
{% macro row(ds, pipelined=false, next=false) %}
    {% if not pipelined %} LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;; {% endif %}
    # Split the signs so each half can be clamped before the final doubling.
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR7 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR8 ; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR3 ;;
    {% for slot in ['LR7', 'LR8'] %}
    MULT.RC.VE LR3 {{ cr.neg_boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT.CYCLIC LR8 {{ cr.s0 }} LR3 {% endif %} ;;
    MULT.EE LR3 {{ cr.half_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR8 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if pipelined %}; INC LR1 1 {% if next %}; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 {% endif %}{% endif %} ;;
    {% if not pipelined %} INC LR1 1 ;; {% endif %}
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if rows <= 32 %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR1 1 ;;
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full, true, not loop.last) }}
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ; INC LR11 {{ chunks }} ;;
next_row:
{% if out0_d1 % 128 %}
    INC LR2 1 ;;
    BEQ LR2 LR11 tail_row ;;
{% endif %}
    {{ row(cr.full) }}
{% if out0_d1 % 128 %}
    B next_row ;;
tail_row:
    {{ row(cr.tail) }}
    SET LR2 CR0 ;;
{% endif %}
    BLT.S LR1 LR12 next_row ;;
{% endif %}
    HALT ;;

{% macro lut(base) %}
{% for r in ['LR0','LR4','LR5','LR6','LR7'] %}
    LD.LUT {{ loop.index0 }} {{ base }} {{ r }} ;;
{% endfor %}
{% endmacro %}
    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR7 4 ; INC LR3 128 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.s0 }} ; ADD LR8 LR3 LR3 ;;
    {{ lut(cr.lut_reciprocal) }}
    {# Divide in a scaled domain so even the near-zero denominator stays finite. #}
    MULT.EE LR0 {{ cr.up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.s0 }} ;;
{% macro mul(idx, scalar, op) %}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }}
{% endmacro %}
{% macro clip(op, slot, fetch=false, step=false) %}
    {{ mul('LR0','LR0',op) }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} {% if fetch %}; LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR8 {% endif %}{% if step %}; INC LR1 1 ; INC LR10 1 {% endif %};;
{% endmacro %}
{% macro cap(slot, fetch) %}
    {{ mul('LR8','CR1','SUB.FIRST') }} ;;
    MULT.EE LR3 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ; LD.MULT.CYCLIC {{ fetch }} {{ cr.s0 }} LR8 ;;
{% endmacro %}
{% macro row(ds, pipelined=false, next=false) %}
    {% if not pipelined %} LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;; {% endif %}
    {# Split signs before capping: a huge opposite-sign lane must not erase the cap during quantization. #}
    {{ clip('SUB.FIRST','LR5',step=pipelined) }}
    {{ clip('ADD.FIRST','LR6',true) }}
    {{ cap('LR7','LR6') }}
    {{ cap('LR5','LR7') }}
    {{ mul('LR8',cr.up,'ADD.FIRST') }} ; LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR8 ;;
    {{ mul('LR8',cr.up,'SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if next %}; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 {% endif %};;
    {% if not pipelined %} INC LR1 1 ;; {% endif %}
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if rows <= 32 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; DEC LR1 1 ;;
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full, true, not loop.last) }}
{% endfor %}
{% else %}
    {% if out0_d1 % 128 %} INC LR11 {{ chunks }} ;; {% endif %}
next_row:
{% if out0_d1 % 128 %}
    INC LR2 1 ;;
    BEQ LR2 LR11 tail_row ;;
{% endif %}
    {{ row(cr.full) }}
{% if out0_d1 % 128 %}
    BEQ LR0 LR0 next_check ;;
tail_row:
    {{ row(cr.tail) }}
    SET LR2 CR0 ;;
next_check:
{% endif %}
    BLT.S LR1 LR14 next_row ;;
{% endif %}
    HALT ;;

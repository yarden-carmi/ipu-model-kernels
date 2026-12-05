{% macro lut(base) %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} {{ ['LR0','LR4','LR5','LR6','LR7'][i] }} ;;
{% endfor %}
{% endmacro %}
    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ;;
    INC LR7 4 ; INC LR8 128 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    {{ lut(cr.lut_exp2) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    {{ lut(cr.lut_reciprocal) }}
{# Scale the divisor in two ranges. The ordinary path retains precision for
   finite quotients; the high-range path stays finite when division saturates. #}
{% for factor, slot in [(cr.factor,'LR4'),(cr.high_factor,'LR5')] %}
    MULT.EE LR0 {{ factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
    {# Keep both reciprocals and the high-range cutoff resident across rows. #}
    LD.MULT R1 LR0 {{ cr.s0 }} ;;
    MULT.EE LR8 {{ cr.threshold }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ; LD.MULT R0 LR5 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.s0 }} LR8 ;;
    LD.MULT R1 LR4 {{ cr.s0 }} ; INC LR2 6 ; INC LR3 7 ;;
{% macro product(index, scalar, acc, qf) %}
    MULT.RC.VE {{ index }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{# Clip each sign independently. The cutoff keeps the high-range path from
   contributing to ordinary quotients; subtract its two halves before adding
   the ordinary path so the decoded zero-row offsets cancel. #}
{% for acc, slot in [('ADD','LR6'),('SUB','LR7')] %}
    {{ product('LR0','LR0',acc ~ '.FIRST',cr.qf_in0) }} ;;
    {{ product('LR8','CR1','SUB',cr.qf_in0) }} ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
{% for acc, slot in [('ADD','LR2'),('SUB','LR3')] %}
    {{ product('LR0','LR8',acc ~ '.FIRST',cr.qf_in0) }} ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.s0 }} LR0 ;;
    {{ product('LR0',cr.high_factor,'ADD.FIRST',cr.qf_out0) }} ; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR0 ;;
    {{ product('LR0',cr.high_factor,'SUB',cr.qf_out0) }} ; LD.MULT.CYCLIC LR2 {{ cr.s0 }} LR0 ;;
    {{ product('LR0',cr.factor,'ADD',cr.qf_out0) }} ; LD.MULT.CYCLIC LR3 {{ cr.s0 }} LR0 ;;
    {{ product('LR0',cr.factor,'SUB',cr.qf_out0) }} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = chunks * out0_d0 %}
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full) }}
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ;;
{% if out0_d1 % 128 %}
    INC LR11 {{ chunks }} ;;
{% endif %}
next_row:
{% if out0_d1 % 128 %}
    INC LR9 1 ;;
    BEQ LR9 LR11 tail_row ;;
{% endif %}
    {{ row(cr.full) }}
{% if out0_d1 % 128 %}
    B next_row ;;
tail_row:
    {{ row(cr.tail) }}
    SET LR9 CR0 ;;
{% endif %}
    BLT.S LR1 LR12 next_row ;;
{% endif %}
    HALT ;;

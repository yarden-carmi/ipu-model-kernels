{% if in0_d2 > 128 and inner < in0_d2 * in0_d3 %}
{% macro compute(mask, next) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ next }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
{% set chunks = (in0_d2 + 127) // 128 %}
{% set group = in0_d1 * chunks %}
column:
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR5 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% set prefetch = '; LD.MULT R0 LR1 ' ~ cr.in0 %}
{% if group <= 32 %}
{% for i in range(group) %}
    {{ compute(cr.tail ~ '.L' if (i + 1) % chunks == 0 else 'CR15.L', '; INC LR3 1 ; BLT.S LR3 ' ~ cr.column_limit ~ ' column' if loop.last else prefetch) }}
{% endfor %}
{% else %}
channel:
{% if chunks > 32 %}
    SET LR6 CR0 ;;
chunk:
    {{ compute('CR15.L', prefetch ~ '; INC LR6 1 ; BLT.S LR6 ' ~ cr.chunk_limit ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ compute('CR15.L', prefetch) }}
{% endfor %}
{% endif %}
    BEQ LR5 {{ cr.channel_limit }} last_channel ;;
    {{ compute(cr.tail ~ '.L', prefetch ~ '; INC LR5 1 ; BEQ CR0 CR0 channel') }}
last_channel:
    {{ compute(cr.tail ~ '.L', '; INC LR3 1 ; BLT.S LR3 ' ~ cr.column_limit ~ ' column') }}
{% endif %}
    HALT ;;
{% else %}
{% macro add_input() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1
{%- endmacro %}
{% macro add_operand(mask) %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
    # Both operands enter ACC through MULT. Input and output share the axis-2 lane layout.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{# Only a multi-chunk plane with a partial last row needs a per-plane loop.
   Single-chunk planes and exact multiples can stream across plane boundaries. #}
{% if in0_d2 > 128 and in0_d2 % 128 != 0 %}
group:
    SET LR5 CR0 ;;
full:
    {{ add_input() }} ;;
    {{ add_operand('CR15.L') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.full_chunks }} full ;;
    {{ add_input() }} ; BEQ LR1 {{ cr.last_row }} final_tail ;;
    {{ add_operand(cr.tail ~ '.L') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BEQ CR0 CR0 group ;;
final_tail:
    {{ add_operand(cr.tail ~ '.L') }} ;;
{% else %}
    BEQ {{ cr.last_row }} CR0 final ;;
loop:
    {{ add_input() }} ;;
    {{ add_operand(cr.tail ~ '.L') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.penultimate_row }} loop ;;
final:
    {{ add_input() }} ;;
    {{ add_operand(cr.tail ~ '.L') }} ;;
{% endif %}
    HALT ;;
{% endif %}

{% set partial = in0_d2 > 128 and in0_d2 % 128 != 0 %}
{% macro first(control='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 {{ control }} ;;
{% endmacro %}
{% macro finish(ds, final=false, advance_tail=false) %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not final %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if advance_tail %}; ADD LR3 LR3 {{ cr.chunks }}{% endif %}; BLT.S LR1 {{ cr.penultimate_row }} loop{% else %}; HALT{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if partial %}; SET LR3 {{ cr.chunk_end }}{% endif %}; BEQ {{ cr.last_row }} CR0 final ;;
loop:
    {{ first('; BEQ LR1 LR3 tail' if partial else '') }}
    {{ finish('CR15.L' if partial else cr.tail ~ '.L') }}
final:
    {{ first() }}
    {{ finish(cr.tail ~ '.L', true) }}
{% if partial %}
tail:
    # Non-final tails always have at least one full row after them.
    {{ finish(cr.tail ~ '.L', advance_tail=true) }}
    B final ;;
{% endif %}

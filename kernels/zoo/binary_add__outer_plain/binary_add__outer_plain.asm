{% macro add_row(mask, next='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ next }} ;;
{% endmacro %}
{% if out0_d1 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rows > 1 %}
loop_flat:
    {{ add_row(cr.tail, '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR1 ' ~ cr.penultimate ~ ' loop_flat') }}
{% endif %}
    {{ add_row(cr.tail) }}
    HALT ;;
{% else %}
{% if out0_d1 <= 256 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
outer:
    {{ add_row('CR15', '; LD.MULT R0 LR1 ' ~ cr.in0) }}
    {{ add_row(cr.tail, '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.outer_last ~ ' outer') }}
    HALT ;;
{% else %}
outer:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    {{ add_row('CR15', '; INC LR2 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR2 ' ~ cr.chunk_penultimate ~ ' loop') }}
    {{ add_row(cr.tail) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.outer_last }} outer ;;
    HALT ;;
{% endif %}
{% endif %}

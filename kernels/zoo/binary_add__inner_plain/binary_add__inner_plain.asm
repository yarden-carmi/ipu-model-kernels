{% macro store(mask, following='') %}
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1 {{ following }} ;;
{% endmacro %}
{% macro add_input() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; SET LR4 LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
plane:
    SET LR2 CR0 ; SET LR8 CR0 ;;
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
    {# Consume the prefetched row and issue the next read in the store word.
       The epilogue never reads past the end of a plane. #}
{% if in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
row:
    {{ add_input() }}
    {{ store(cr.last_tail, '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR2 ' ~ cr.penultimate ~ ' row') }}
{% endif %}
    {{ add_input() }}
    {{ store(cr.last_tail) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.planes }} next_plane ;;
    HALT ;;
next_plane:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B plane ;;
{% else %}
height:
    SET LR3 CR0 ;;
full_chunk:
    {{ add_input() }}
    {{ store('CR15', '; INC LR3 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR3 ' ~ cr.full_chunks ~ ' full_chunk') }}
    {{ add_input() }}
    {{ store(cr.last_tail) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.height }} next_height ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.planes }} next_plane ;;
    HALT ;;
next_height:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B height ;;
next_plane:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B plane ;;
{% endif %}

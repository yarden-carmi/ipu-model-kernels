{% macro finish_row() -%}
MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
    INC LR2 128 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    {# Capture the input row as in the fork; the branch sees the previous row. #}
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; BEQ LR4 {{ cr.stop_cursor }} final ;;
    {{ finish_row() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BEQ LR0 CR0 loop ;;
final:
    {# Drain the last row without prefetching past the input. #}
    {{ finish_row() }} ;;
    HALT ;;

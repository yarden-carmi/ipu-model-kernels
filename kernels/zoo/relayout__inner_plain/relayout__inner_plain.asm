{# Walk columns in input row order. A full output block's store also
   preloads the first input row for the next block of that column. #}
{% macro pick() %}
    MULT.EE LR13 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.active }}.H ; INC.MODP2 LR7 CR1 7 ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 LR1 ; SET LR10 {{ cr.columns }} ; SET LR13 CR0 ;;
column:
    SET LR3 LR12 ; SUB LR7 LR0 CR1 ; ADD LR8 LR12 {{ cr.tail_last }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if in0_d1 > 128 %}
    ADD LR9 LR12 {{ cr.full_last }} ;;
full_gather:
    {{ pick() }} ADD LR3 LR3 {{ cr.step }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BNE LR7 {{ cr.penultimate }} full_gather ;;
    {{ pick() }} ADD LR3 LR3 {{ cr.step }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BNE LR3 LR9 full_gather ;;
{% endif %}
{% if (in0_d1 - 1) % 128 > 0 %}
tail_gather:
    {{ pick() }} ADD LR3 LR3 {{ cr.step }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BNE LR3 LR8 tail_gather ;;
{% endif %}
    {{ pick() }} INC LR2 1 ; DEC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC.MODP2 LR13 CR1 7 ; BEQ LR10 CR0 next_batch ;;
    {% if in0_d2 > 128 %}
    BNE LR13 CR0 column ;;
    INC LR12 1 ; B column ;;
    {% else %}
    B column ;;
    {% endif %}
next_batch:
    ADD LR1 LR1 {{ cr.batch_rows }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;

{# Two queries in separate cyclic rows. Each padded key is loaded once per
   pair; the reductions write directly to the two halves of the store row. #}
{% macro dot(slot, lane) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.dot_width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.dot_width }}.L ; INC {{ lane }} 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
head:
    SET LR5 LR1 ; SET LR7 {{ cr.pair_width }} ; ADD LR8 LR2 LR13 ;;
pair:
    ADD LR9 LR5 {{ cr.a_stride }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR10 LR3 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR13 ; DEC LR11 1 ; SET LR12 {{ cr.s0_n }} ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; DEC LR12 1 ;;
{% if s0_n > 1 %}
column:
    {{ dot('LR2', 'LR11') }} ;;
    {{ dot('LR8', 'LR12') }} ; LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ; BLT.S LR11 LR14 column ;;
{% endif %}
    {{ dot('LR2', 'LR11') }} ;;
    {{ dot('LR8', 'LR12') }} ; LD.MULT R0 LR6 {{ cr.bias }} ; ADD LR5 LR9 {{ cr.a_stride }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.out_width }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; DEC LR7 1 ; INC LR6 1 ;;
    INC LR4 1 ; BNE LR7 CR0 pair ;;
    ADD LR3 LR3 {{ cr.head_rows }} ; INC LR2 {{ s0_k }} ;;
    BEQ LR3 LR15 done ;;
    BLT.S LR2 LR13 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;

{# A head is one aligned K-wide window of a producer row. B has one
   K-vector per address, so the next column can load in the dot word. #}
{% set kd = cr.widths ~ '.L' %}
{% set nd = cr.widths ~ '.H' %}
{% macro dot() -%}
    MULT.RC.VV LR2 R0 0 LR0 {{ kd }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ kd }} ;
{%- endmacro %}
batch:
    SET LR4 LR10 ; SET LR2 CR0 ; SET LR3 {{ cr.heads }} ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR7 LR6 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; DEC LR8 1 ;;
{% if s0_n > 1 %}
columns:
    {{ dot() }} INC LR8 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; BLT.S LR8 {{ cr.col_last }} columns ;;
{% endif %}
    {{ dot() }} LD.MULT R0 LR5 {{ cr.bias }} ; INC LR8 1 ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ nd }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ nd }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
{% if s0_k == 128 %}
    INC LR4 1 ;;
{% else %}
    BEQ LR2 CR0 upper ;;
    SET LR2 CR0 ; INC LR4 1 ; B row_step ;;
upper:
    INC LR2 64 ;;
{% endif %}
row_step:
    INC LR5 1 ; BLT.S LR5 {{ cr.row_last }} row ;;
    SET LR6 LR7 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
end_batch:
    ADD LR10 LR10 {{ cr.a_batch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;

{% set chunks = (out0_d2 + 127) // 128 %}
{% macro apply_row(i) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if i == chunks - 1 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; {% if i == chunks - 1 %}ADD LR1 LR1 {{ cr.skip }} ; INC LR4 1 ; BLT.S LR4 LR10 row{% else %}INC LR1 1{% endif %} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR5 CR0 ; DEC LR2 1 ;;
    DEC LR10 1 ; DEC LR11 1 ;;
batch:
    SET LR1 LR3 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
{% for i in range(chunks) %}
    {{ apply_row(i) }}
{% endfor %}
    INC LR3 {{ chunks }} ; INC LR5 1 ; BLT.S LR5 LR11 batch ;;
    HALT ;;

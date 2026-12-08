{% macro row(ds, next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}
{% endmacro %}
    DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d1 <= 128 or in0_d1 % 128 == 0 %}
row:
    {{ row(cr.out_ds if in0_d1 <= 128 else cr.active, true) }} ; BLT.S LR1 LR9 row ;;
    {{ row(cr.out_ds if in0_d1 <= 128 else cr.active, false) }} ;;
{% else %}
pixel:
    SET LR3 CR0 ;;
chunk:
    {{ row(cr.active, true) }} ; INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks }} chunk ;;
    {{ row(cr.out_ds, true) }} ; BLT.S LR1 {{ cr.last_row }} pixel ;;
{% endif %}
    HALT ;;

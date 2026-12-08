{% macro relu_row(ds, control) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; {{ control }} ;;
{% endmacro %}
{% set pack = [1, 128 // out0_d3] | max %}
{% if out0_d2 > pack and out0_d2 % pack %}
# Each plane has a different store mask for its last group.
    DEC LR2 1 ;;
plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
full:
{{ relu_row(cr.out_ds, 'INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR3 ' ~ cr.full_limit ~ ' full') }}
{{ relu_row(cr.tail_ds, 'INC LR1 1 ; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' plane') }}
    HALT ;;
{% else %}
    DEC LR2 1 ; DEC LR9 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + pack - 1) // pack) > 1 %}
row:
{{ relu_row(cr.out_ds, 'INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR1 LR9 row') }}
{% endif %}
{{ relu_row(cr.out_ds, 'HALT') }}
{% endif %}

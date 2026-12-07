{% macro product() %}
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% endmacro %}
{% macro finish_product() %}MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% if (out0_d2 * out0_d3) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ; BEQ {{ cr.last }} CR0 last ;;
loop:
    {{ product() }}
    {{ finish_product() }} ; {{ store(cr.width) }} ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 {{ cr.penultimate }} loop ;;
last:
    {{ product() }}
    {{ finish_product() }} ; {{ store(cr.width) }} ; INC LR1 1 ;;
    {{ store(cr.width) }} ;;
    HALT ;;
{% else %}
    # A packed channel plane ends in its own partial row.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ; SET LR3 {{ cr.plane_penultimate }} ;;
plane:
{% if out0_d2 * out0_d3 > 128 %}
    {{ product() }}
    {{ finish_product() }} ; {{ store(cr.width) }} ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 LR3 plane ;;
{% endif %}
    {{ product() }}
    {{ finish_product() }}{% if out0_d2 * out0_d3 > 128 %} ; {{ store(cr.width) }}{% endif %} ; INC LR1 1 ;;
    {{ store(cr.tail) }} ; BLT.S LR2 {{ cr.last }} next_plane ;;
    HALT ;;
next_plane:
    INC LR2 1 ; ADD LR3 LR3 {{ cr.plane_rows }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; B plane ;;
{% endif %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
{% if (in0_d2 * in0_d3) % 128 == 0 %}
even_copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BLT.S LR2 {{cr.total_rows_minus_one}} even_copy ;;
    HALT ;;
{% else %}
{% if (in0_d2 * in0_d3 + 127) // 128 <= 32 %}
plane:
{% for i in range((in0_d2 * in0_d3 + 127) // 128) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.last_row_ds if loop.last else cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} {% if loop.last %}; INC LR4 1 ; BLT.S LR4 {{cr.plane_count_minus_one}} plane{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
plane:
    SET LR3 CR0 ;;
{% if in0_d2 * in0_d3 > 128 %}
copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BLT.S LR3 {{cr.row_count_minus_one}} copy ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.last_row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BLT.S LR4 {{cr.plane_count}} plane ;;
    HALT ;;
{% endif %}
{% endif %}

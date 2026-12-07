{% if in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if in0_d0 * in0_d1 * in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
dense:
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.correction }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense ;;
{% endif %}
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.correction }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
group:
{% for i in range((in0_d3 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ cr.ds_pair }}.{{ 'L' if loop.last else 'H' }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.correction }} 0 LR0 {{ cr.ds_pair }}.{{ 'L' if loop.last else 'H' }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ 'L' if loop.last else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 {% if loop.last %}; INC LR2 1 ; BLT.S LR2 {{ cr.last_group }} group{% endif %} ;;
{% endfor %}
    HALT ;;
{% endif %}

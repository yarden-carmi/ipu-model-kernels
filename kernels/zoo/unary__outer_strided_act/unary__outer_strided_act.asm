    DEC LR2 1 ; SET LR3 CR0 ; SET LR4 CR1 ;;
batch:
    SET LR1 LR3 ; SET LR5 CR0 ;;
column:
{% if (in0_d1 + 127) // 128 <= 32 %}
{% for i in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {% if loop.last %}{{ cr.out_ds }}.H{% else %}{{ cr.active }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 {% if loop.last %}; INC LR5 1{% endif %} ;;
{% endfor %}
{% else %}
    SET LR6 CR1 ;;
{% if (in0_d1 + 127) // 128 > 1 %}
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.chunks_minus_one }} chunk ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ;;
{% endif %}
    ADD LR1 LR1 {{ cr.in_step }} ; BLT.S LR5 {{ cr.columns }} column ;;
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.batches }} batch ;;
    HALT ;;

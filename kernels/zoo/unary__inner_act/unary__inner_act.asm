{% macro row(ds, last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if last %}; INC LR5 1 ; BLT.S LR5 {{ cr.y_end }} spatial {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
batch:
    SET LR4 CR0 ; SET LR7 LR6 ;;
channel:
    SET LR2 LR7 ; SET LR5 CR0 ;;
    DEC LR2 1 ;;
spatial:
{% for i in range((out0_d3 + 127) // 128) %}
    {{ row(cr.out_ds if i == (out0_d3 + 127) // 128 - 1 else cr.active, i == (out0_d3 + 127) // 128 - 1) }}
{% endfor %}
    ADD LR7 LR7 {{ cr.channel_step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.c_end }} channel ;;
    ADD LR6 LR6 {{ cr.plane }} ; INC LR3 1 ; BLT.S LR3 {{ cr.n_end }} batch ;;
    HALT ;;

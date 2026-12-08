    SET LR3 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
batch:
{% for b in range((in0_d1 + 127) // 128) %}
    SET LR4 CR0 ;;
channel_{{ b }}:
    SET LR1 LR3 ; SET LR5 CR0 ;;
{% if b %}    INC LR1 {{ b }} ;; {% endif %}
row_{{ b }}:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for group in range((in0_d3 + 31) // 32) %}
{% for x in range(group * 32, [group * 32 + 32, in0_d3] | min) %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.single }}.L ; INC LR6 1 ; INC LR1 {{ (in0_d1 + 127) // 128 }} {% if x == in0_d3 - 1 %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% else %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} row_{{ b }} ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.channel_limit if b == (in0_d1 + 127) // 128 - 1 else cr.full_channels }} channel_{{ b }} ;;
{% endfor %}
    ADD LR3 LR3 {{ cr.batch_step }} ; INC LR7 1 ; BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;

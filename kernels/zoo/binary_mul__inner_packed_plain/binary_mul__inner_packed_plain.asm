{% set pack = 8 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set per_group = (pack * in0_d3 + 127) // 128 %}
{% set rows = groups * per_group %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR0 1 ; DEC LR2 1 ; DEC LR5 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
channel:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ; INC LR0 1 ; INC.MODP2 LR5 CR1 7 ;;
{% for i in range(rows) %}
    MULT.RC.VE LR3 LR5 0 LR3 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail_ds if loop.last else (cr.packed_ds if i % per_group == per_group - 1 else cr.full_ds)) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ; INC LR0 1 {% else %}; INC LR4 1 ; BNE LR5 {{ cr.lane_last }} no_advance {% endif %} ;;
{% endfor %}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
no_advance:
    BLT.S LR4 {{ cr.channels_last }} channel ;;
    HALT ;;

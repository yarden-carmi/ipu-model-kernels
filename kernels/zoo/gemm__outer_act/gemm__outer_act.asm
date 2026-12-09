    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
spatial_row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 LR2 ; SET LR7 CR0 ; SET LR8 LR5 ;;
{% if in0_d3 > 128 %}
    SET LR11 CR0 ;;
{% endif %}
pixel:
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one_ds }}.L ; SET LR9 CR0 {% if (k + 127) // 128 <= 32 %}; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% if (k + 127) // 128 <= 32 %}
{% for c in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; INC LR6 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.chunks_last }} chunk ;;
{% endif %}
{% if in0_d3 > 128 %}
    INC LR7 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.width }} more_pixel ;;
{% else %}
    INC LR7 1 ; BLT.S LR7 {{ cr.width }} more_pixel ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; SET LR5 LR8 ;;
    INC LR5 1 ; BLT.S LR4 {{ cr.nlast }} channel ;;
    SET LR2 LR6 ; INC LR1 1 ; BLT.S LR1 {{ cr.rows }} spatial_row ;;
    HALT ;;
more_pixel:
{% if in0_d3 > 128 %}
    BEQ LR7 {{ cr.lanes }} full_store ;;
{% endif %}
    SET LR8 LR5 ; B pixel ;;
{% if in0_d3 > 128 %}
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 CR0 ; SET LR8 LR5 ; B pixel ;;
{% endif %}

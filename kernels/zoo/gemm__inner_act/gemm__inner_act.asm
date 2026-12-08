    SET LR0 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR13 CR0 ;;
spatial:
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR10 LR13 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR8 1 ; SUB LR10 LR10 {{ cr.spatial_rows }} ;;
reduction:
{% if k <= 32 %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.spatial_rows }} ;;
{% for channel in range(k) %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds if in0_d3 <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% if channel + 1 < k %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds if in0_d3 <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.spatial_rows }} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds if in0_d3 <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
{% endfor %}
{% else %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.spatial_rows }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds if in0_d3 <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds if in0_d3 <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.k }} reduction ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.spatial_rows }} spatial ;;
    SET LR14 LR8 ; INC LR12 1 ;;
    INC LR14 1 ;;
    BLT.S LR12 {{ cr.n }} channel ;;
    HALT ;;

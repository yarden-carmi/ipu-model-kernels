    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR14 {{ cr.pixels }} ; SET LR13 CR0 ; DEC LR11 1 ;;
    DEC LR14 1 ;;
plane:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if ((in0_d3 + 1) // 2) * ((2 * in0_d2 + 511) // 512) * 4 <= 32 %}
{% for i in range(((in0_d3 + 1) // 2) * ((2 * in0_d2 + 511) // 512) * 4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR10 1 ; INC LR11 1 {% if not loop.last %}; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR10 1 ; INC LR11 1 ; INC LR12 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; BLT.S LR12 LR14 row ;;
{% endif %}
    INC LR6 1 ; INC LR13 1 ; BLT.S LR6 {{ cr.blocks }} plane ;;
    SET LR6 CR0 ; BLT.S LR13 {{ cr.total_rows }} plane ;;
    HALT ;;

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR8 CR0 ;;
batch:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ;;
    LD.MULT R1 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ;;
    SET LR3 CR0 ;;
tile:
    SET LR4 LR2 ; SET LR5 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR15 ;;
    {% macro pair(i) %}
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; ADD LR4 LR4 {{ cr.tiles }} ; {% if i > 0 %}INC LR7 1 ;{% endif %} LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if i + 1 < s0_k // 2 %} ADD LR4 LR4 {{ cr.tiles }} ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR15 ; {% endif %} ;;
    {% endmacro %}
    {% for i in range(s0_k // 2) %}{{ pair(i) }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR15 ;;
    MULT.RC.VE LR15 {{ cr.scale }} 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.tiles }} tile ;;
    ADD LR2 LR2 {{ cr.skip }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_b }} batch ;;
    HALT ;;

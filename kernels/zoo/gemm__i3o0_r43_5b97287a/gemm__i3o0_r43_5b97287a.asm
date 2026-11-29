    SET LR0 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
position:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.groups }} ;;
group:
{% if bias %}
    LD.MULT R0 LR10 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR2 CR0 ; SET LR4 LR11 ; SET LR5 CR0 ;;
    INC LR5 7 ;;
feature:
{% for b in range(in0_d0) %}
    SET LR3 LR6 ; SET LR13 LR4 ;;
    DEC LR13 1 ;;
{% for j in range(b * in0_d1) %}
    ADD LR3 LR3 {{ cr.pitch }} ;;
{% endfor %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; INC LR13 1 ;;
{% for c in range(in0_d1) %}
{% if c % 2 == 0 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; INC LR13 1 ;;
{% elif c + 1 < in0_d1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; INC LR13 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ;;
{% endif %}
{% endfor %}
    INC LR2 1 ;;
{% endfor %}
    ADD LR4 LR4 {{ cr.in0_d1 }} ; DEC LR5 1 ; BNE LR5 CR0 feature ;;
    DEC LR12 1 ; INC LR10 1 ;;
    BEQ LR12 CR0 last_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR11 LR4 ; B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; DEC LR8 1 ;;
    INC LR6 {{ in0_d1 // 2 }} ; BNE LR8 CR0 position ;;
    HALT ;;

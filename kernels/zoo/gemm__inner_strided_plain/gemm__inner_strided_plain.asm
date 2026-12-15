    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR2 1 ; DEC LR4 1 ; DEC LR5 1 ;;
    INC LR6 4 ; INC LR7 11 ;;
tile:
    LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
row:
    LD.MULT R0 LR3 {{cr.in0}} ; INC LR3 1 ; SET LR1 {{cr.minusone}} ;;
{% for g in range(2) %}
{% for i in range(32) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR1 1{% if g == 1 and i == 31 %} ; BLT.S LR3 LR7 row{% endif %} ;;
{% endfor %}
{% endfor %}
    LD.MULT.CYCLIC LR4 {{cr.in1}} LR0 ; INC LR4 1 ; DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; BLT.S LR5 LR6 tile ;;
    HALT ;;

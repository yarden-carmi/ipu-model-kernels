    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; DEC LR2 1 ;;
    SET LR9 CR0 ; DEC LR6 1 ;;
    INC LR9 126 ;;
group:
    SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% for i in range(32) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L {% if i %}; INC LR5 1{% endif %} ; INC LR6 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR6 LR9 next ;;
    SET LR6 CR0 ; INC LR1 1 ;;
    DEC LR6 1 ;;
next:
    BLT.S LR8 {{cr.groups}} group ;;
    HALT ;;

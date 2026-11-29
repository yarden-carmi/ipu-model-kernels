{% macro step(b, i) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; DEC LR9 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
{% endfor %}
    SET LR11 {{ cr.in0_d1 }} ;;
token:
    SET LR2 CR0 ; SET LR12 {{ cr.ngroups }} ;;
channel:
    LD.MULT R0 LR2 {{ cr.coeff }} ; SET LR3 LR10 ;;
    DEC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 {{ cr.kgroups }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ;;
group:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(8) %}
{% for b in range(in0_d0) %}
    {{ step(b, i) }}
{% endfor %}
{% endfor %}
    DEC LR13 1 ; BNE LR13 CR1 group ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
    ADD LR10 LR10 {{ cr.kgroups }} ; DEC LR11 1 ; BNE LR11 CR1 token ;;
    HALT ;;

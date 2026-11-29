{# Each group of eight features occupies sixteen lanes per feature. #}
    SET LR15 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.pairs }} ; SET LR14 CR0 ;;
    INC LR14 128 ;;
pair:
{% for parity in range(2) %}
    SET LR4 {% if parity %}{{ cr.parity }}{% else %}CR0{% endif %} ; SET LR11 {{ cr.groups }} ; SET LR12 CR0 ;;
group{{ parity }}:
{% if bias %}
    LD.MULT R1 LR12 {{ cr.b }} ;;
    INC LR12 1 ;;
    MULT.VE LR14 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    MULT.EE LR15 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR0 CR0 ; SET LR6 CR0 ;;
    INC LR6 8 ;;
feature{{ parity }}:
    SET LR3 LR8 ; SET LR2 LR4 ;;
{% for batch in range(4) %}
    SET LR13 LR3 ;;
{% for channel in range(4) %}
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.w }} LR15 {% if channel == 1 %}; INC LR13 1{% endif %} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR2 1 ;;
{% endfor %}
{% if batch != 3 %}
    SET LR2 LR4 ; INC LR0 1 ; ADD LR3 LR3 {{ cr.step }} ;;
{% endif %}
{% endfor %}
    INC LR0 1 ; INC LR4 4 ; DEC LR6 1 ; BNE LR6 CR1 feature{{ parity }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; DEC LR11 1 ; BNE LR11 CR1 group{{ parity }} ;;
{% if not parity %}    INC LR8 2 ;;{% endif %}
{% endfor %}
    INC LR8 2 ; DEC LR10 1 ; BNE LR10 CR1 pair ;;
    HALT ;;

{% macro copy(n, mask, group_loop=false) %}
{% for k in range((n + 127) // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ mask if k == (n-1)//128 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if group_loop and k == (n-1)//128 %}; INC LR4 1 ; BLT.S LR4 {{ cr.groups }} group{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
plane:
{% if in0_d2 >= 4 %}
    SET LR4 CR0 ;;
group:
    {{ copy(4 * in0_d3, cr.full_mask, true) }}
{% endif %}
{% if in0_d2 % 4 %}
    {{ copy((in0_d2 % 4) * in0_d3, cr.tail_mask) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;

{% set ds = cr.dsout ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set pack = 2 if s0_n == 64 else 1 %}
{% macro group(first=false, next=false, branch=false) %}
{% for j in range(pack) %}
    MULT.RC.VE LR{{ 0 if j == 0 else 10+j-1 }} LR8 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first and j == 0 else '' }} ;
    INC LR8 1 ; {% if j == pack-1 and next %}LD.MULT.CYCLIC LR7 {{ cr.scaled }} LR0 ; INC LR7 1 ; {% endif %}
    {% if j == pack-1 and not next %}LD.MULT R0 LR4 {{ cr.bias }} ; {% endif %}
    {% if j == pack-1 and branch %}BLT.S LR8 LR9 reduce{% endif %} ;;
{% endfor %}
{% endmacro %}
    {# Scaling a packed RHS row by a power of two shifts only its row exponent. #}
    SUB LR10 LR13 CR1 ; LD.MULT R0 LR11 {{ cr.in1 }} ; BEQ LR11 LR13 scale_last ;;
scale_rhs:
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dsout }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dsout }}.H {{ cr.qf_in1 }}.L {{ cr.scaled }} LR12 ;
    SET LR12 LR11 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in1 }} ; BLT.S LR11 LR10 scale_rhs ;;
scale_last:
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dsout }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dsout }}.H {{ cr.qf_in1 }}.L {{ cr.scaled }} LR11 ;;
    SET LR10 CR0 ;;
    {% for j in range(1, pack) %}
    INC LR{{ 10+j-1 }} {{ j*s0_n }} ;;
    {% endfor %}
    DEC LR3 1 ;;
    SET LR14 {{ cr.s0_m }} ;;
    DEC LR14 1 ;;
head:
    SET LR4 CR0 ; SET LR5 LR1 ; ADD LR9 LR2 {{ cr.s0_k }} ;;
    DEC LR9 {{ pack + 2 }} ;;
row:
    SUB LR8 LR2 CR1 ; SET LR7 LR3 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.scaled }} LR0 ; INC LR7 1 ;;
    {{ group(true, s0_k > pack) }}
{% if s0_k > 2*pack %}
reduce:
    {{ group(false, true, true) }}
{% endif %}
{% if s0_k > pack %}
    {{ group() }}
{% endif %}
    {% for part in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ;
    {% if part < 2 %}ADD LR12 {{ 'LR4' if part == 0 else 'LR12' }} {{ cr.s0_m }} ; LD.MULT R0 LR12 {{ cr.bias }} ;
    {% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ;;
    {% endif %}{% if part < 2 %};;{% endif %}
    {% endfor %}
    INC LR6 1 ; INC LR4 1 ; ADD LR5 LR5 {{ cr.astride }} ; BLT.S LR4 LR14 row ;;
    SET LR3 LR7 ; INC.MODP2 LR2 {{ cr.s0_k }} 7 ;;
    {% if s0_k == 128 %}INC LR1 1 ;;{% else %}
    BNE LR2 CR0 next_head ;;
    INC LR1 1 ;;
    {% endif %}
next_head:
    DEC LR15 1 ; BLT.S CR1 LR15 head ;;
    HALT ;;

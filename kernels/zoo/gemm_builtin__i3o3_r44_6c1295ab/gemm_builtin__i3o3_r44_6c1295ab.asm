{% macro product(last=false, branch='') %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 1{% endif %} ; INC LR7 1 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.n }} ; DEC LR2 1 ;;
channel:
    SET LR4 CR0 ; SET LR5 {{ cr.spatial }} ;;
spatial:
    SET LR6 LR1 ;;
    DEC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for pass in range(2) %}
    SET LR9 LR4 ;;
    DEC LR9 1 ;;
{% for c in range((k + 127) // 128) %}
{% set count = [128, k - c * 128] | min %}
    LD.MULT R0 LR6 {{ cr.coeff }} ; INC LR6 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 1 ;;
{% if count <= 32 %}
{% for i in range(count) %}    {{ product(loop.last) }}
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
    INC LR8 {{ count - 3 }} ;;
reduce_{{ pass }}_{{ c }}:
    {{ product(false, '; BLT.S LR7 LR8 reduce_' ~ pass ~ '_' ~ c) }}
    {{ product(true) }}
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR4 LR4 {{ cr.k }} ; DEC LR5 1 ;;
    BNE LR5 CR0 spatial ;;
    ADD LR1 LR1 {{ cr.coeffstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 channel ;;
    HALT ;;

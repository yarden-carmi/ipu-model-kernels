{# Channel vectors are native rows; input columns precede rows. #}
{% macro tap(dx, dy) %}
{% if dx < 0 %}    SET LR3 LR2 ; BEQ LR5 CR0 skip_{{dx+1}}_{{dy+1}} ;;
{% elif dx > 0 %}    SET LR3 LR2 ; BGE.S LR5 {{cr.lastwidth}} skip_{{dx+1}}_{{dy+1}} ;;
{% else %}    SET LR3 LR2 ;;
{% endif %}
{% if dy < 0 %}    BEQ LR4 CR0 skip_{{dx+1}}_{{dy+1}} ;;
{% elif dy > 0 %}    BGE.S LR4 {{cr.lastheight}} skip_{{dx+1}}_{{dy+1}} ;;
{% endif %}
{% if dx < 0 %}    SUB LR3 LR3 {{cr.colstep}} ;;
{% elif dx > 0 %}    ADD LR3 LR3 {{cr.colstep}} ;;
{% endif %}
    LD.MULT R0 LR3 {{cr.in0}} {% if dy < 0 %}; SUB LR3 LR3 {{cr.chunks}}{% elif dy > 0 %}; ADD LR3 LR3 {{cr.chunks}}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX ;;
skip_{{dx+1}}_{{dy+1}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
row:
    SET LR5 CR0 ; SET LR6 LR1 ;;
column:
    SET LR2 LR6 ; SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX.FIRST ;;
{% for dx in range(-1, 2) %}{% for dy in range(-1, 2) %}{% if dx != 0 or dy != 0 %}{{tap(dx, dy)}}{% endif %}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 {{cr.chunks}} chunk ;;
    ADD LR6 LR6 {{cr.colstep}} ; INC LR5 2 ;;
    ADD LR6 LR6 {{cr.colstep}} ;;
    BLT.S LR5 {{cr.width}} column ;;
    ADD LR1 LR1 {{cr.chunks}} ; INC LR4 2 ;;
    ADD LR1 LR1 {{cr.chunks}} ;;
    BLT.S LR4 {{cr.height}} row ;;
    HALT ;;

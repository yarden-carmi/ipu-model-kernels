{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 {{extra}} ;;
{% endmacro %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.s0_m}} ; SET LR12 CR0 ;;
    DEC LR12 1 ; DEC LR5 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
tile:
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.in1}} ; SET LR2 LR8 ; SET LR7 {{cr.chunks}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD ;;
{% if s0_k >= 128 %}
chunk:
    SET LR3 LR12 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% for group in range(4) %}
{% for lane in range(32) %}
    {{mac('; DEC LR7 1' if group == 3 and lane == 30 else ('; BNE LR7 ' ~ ('CR1' if s0_k % 128 else 'CR0') ~ ' chunk' if group == 3 and lane == 31 else ''))}}
{% endfor %}
{% endfor %}
{% endif %}
{% if s0_k % 128 %}
    SET LR3 LR12 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% for group in range((s0_k % 128 + 31) // 32) %}
{% for lane in range([32, s0_k % 128 - 32 * group] | min) %}
    {{mac()}}
{% endfor %}
{% endfor %}
{% endif %}
    DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
    {{store(cr.full)}}
    B tile ;;
tail:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR6 CR0 tile ;;
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;

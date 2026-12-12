{# A weight row holds 128 output channels for one K coordinate. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{f}} {{qi}} ; ACC.ADD{% endmacro %}
{% macro input() %}LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1{% endmacro %}
{% macro bias() %}MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{qi}} ; ACC.ADD.FIRST{% endmacro %}
{% macro output(ds) %}ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5{% endmacro %}
{% set aligned = s0_k % 128 == 0 %}
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR10 {{cr.s0_m}} ;;
    SET LR12 {{cr.slot}} ;;
    DEC LR12 {{4 if aligned else 3}} ; DEC LR8 1 ; DEC LR11 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ; {{ weight() }} ;;
{% if aligned %}
    {{ bias() }} ; {{ input() }} ;;
chunk:
    SET LR3 LR11 ; DEC LR9 1 ; {{ weight() }} ;;
lane:
    {{ mac() }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 LR12 lane ;;
    {{ mac() }} ; {{ weight() }} ; INC LR3 1 ; BEQ LR9 CR0 final_chunk ;;
    {{ mac() }} ; INC LR3 1 ; {{ input() }} ; B chunk ;;
final_chunk:
    {{ mac() }} ; INC LR3 1 ; LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
{% else %}
    {{ bias() }} ;;
chunk:
    {{ input() }} ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 LR12 ; {{ weight() }} ;;
    DEC LR3 1 ;;
    BNE LR9 CR0 lane ;;
    {% if s0_k % 128 == 1 %}
    B last_lane ;;
    {% else %}
    SET LR7 CR0 ;;
    {% if s0_k % 128 == 2 %}
    DEC LR7 1 ;;
    {% elif s0_k % 128 > 3 %}
    INC LR7 {{s0_k % 128 - 3}} ;;
    {% endif %}
    {% endif %}
lane:
    {{ mac() }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    {{ mac() }} ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    {{ output(cr.full) }} ;;
    INC LR5 1 ; B tile ;;
last_tile:
    {{ output(cr.tail) }} ; DEC LR10 1 ; ADD LR8 LR8 {{cr.chunks}} ;;
    INC LR5 1 ; BNE LR10 CR0 row ;;
    HALT ;;

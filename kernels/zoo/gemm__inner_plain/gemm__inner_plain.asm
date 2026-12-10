{% set ds = cr.full ~ '.L' %}
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR9 {{cr.batches}} ;;
row:
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR15 {{cr.tiles}} ;;
tile:
    SET LR11 LR2 ; LD.MULT R0 LR7 {{cr.b}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% macro chunk(width, name) %}
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; {% if width == 2 %}DEC LR8 1 ; {% elif width > 3 %}INC LR8 {{width - 3}} ; {% endif %}LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ;;
{% if width > 1 %}
dot_{{name}}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ds}} {{cr.qf_in0}}.L ; ACC.ADD ; INC LR5 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; BLT.S LR1 LR8 dot_{{name}} ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ds}} {{cr.qf_in0}}.L ; ACC.ADD ; INC LR5 1 ; INC LR11 1 ; INC LR1 1 ;;
{% endmacro %}
{% if s0_k // 128 %}
    SET LR6 CR0 ;;
    INC LR6 {{s0_k // 128}} ;;
chunks:
    {{chunk(128, 'full')}}
    DEC LR6 1 ; BNE LR6 CR1 chunks ;;
{% endif %}
{% if s0_k % 128 %}{{chunk(s0_k % 128, 'tail')}}{% endif %}
    LD.MULT R0 LR10 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ; ADD LR2 LR2 {{cr.pitch}} ; DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    HALT ;;

{% macro dot(label, count, size) %}
    SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.pitch }} ;;
{% if size > 1 %}
{{ label }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.pitch }} ; INC LR3 1 ; BLT.S LR3 {{ count }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; DEC LR5 1 ;;
    INC LR10 {{ out0_d0 - 1 }} ;;
batch:
    SET LR8 CR0 ; SET LR12 CR0 ;;
    INC LR8 {{ n // out1_d3 - 1 }} ;;
group:
    SET LR7 CR0 ;;
    INC LR7 {{ out1_d3 - 1 }} ;;
feature:
    SET LR14 CR0 ; SET LR9 {{ cr.pitch }} ;;
    DEC LR9 1 ;;
tile:
    ADD LR1 LR13 LR14 ; SET LR2 LR12 ;;
    SUB LR1 LR1 {{ cr.pitch }} ; DEC LR2 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if k // 128 %}
{% if k // 128 <= 32 %}
    SET LR4 CR0 ;;
    INC LR4 125 ;;
{% for j in range(k // 128) %}
    {{ dot('full_dot_' ~ j, 'LR4', 128) }}
{% endfor %}
{% else %}
    SET LR15 CR0 ; SET LR4 CR0 ;;
    INC LR4 125 ; INC LR15 {{ k // 128 - 1 }} ;;
chunk:
    {{ dot('full_dot', 'LR4', 128) }}
    DEC LR15 1 ; BNE LR15 CR0 chunk ;;
{% endif %}
{% endif %}
{% if k % 128 %}
    SET LR4 CR0 ;;
    INC LR4 {{ (k - 1) % 128 }} ;;
    DEC LR4 2 ;;
    {{ dot('tail_dot', 'LR4', k % 128) }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR11 LR6 ; SET LR15 CR0 ;;
    INC LR15 {{ out1_d1 // (n // out1_d3) - 1 }} ;;
repeat_store:
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR11 ;;
    ADD LR11 LR11 {{ cr.repeatstep }} ; DEC LR15 1 ; BNE LR15 CR0 repeat_store ;;
    INC LR6 1 ; INC LR14 1 ; DEC LR9 1 ; BNE LR9 CR0 tile ;;
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR7 1 ; BNE LR7 CR0 feature ;;
    ADD LR6 LR6 {{ cr.groupskip }} ; DEC LR8 1 ; BNE LR8 CR0 group ;;
    ADD LR13 LR13 {{ cr.batchstep }} ; DEC LR10 1 ; BNE LR10 CR0 batch ;;
    HALT ;;

{% macro dot(count, label, size) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 LR11 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.plane }} ;;
{% if size > 1 %}
    SET LR7 {{ count }} ;;
    DEC LR7 2 ;;
{{ label }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.plane }} ; BLT.S LR3 LR7 {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 LR11 ; SET LR8 CR0 ;;
    SET LR15 {{ cr.batches }} ;;
batch:
    SET LR14 {{ cr.height }} ;;
row:
    SET LR6 CR0 ; SET LR13 LR12 ;;
channel:
    SET LR9 {{ cr.width }} ; SET LR10 LR8 ;;
tile:
    SET LR4 LR6 ; SUB LR2 LR10 {{ cr.plane }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot(cr.c128 if chunk < k // 128 else cr.rem, 'coarse_' ~ chunk, [128, k - chunk * 128] | min) }}
{% endfor %}
    SUB LR2 LR10 {{ cr.plane }} ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot(cr.c128 if chunk < k // 128 else cr.rem, 'fine_' ~ chunk, [128, k - chunk * 128] | min) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;
    SET LR6 LR4 ;;
    INC LR6 1 ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR8 LR8 {{ cr.width }} ; DEC LR14 1 ; BNE LR14 CR1 row ;;
    ADD LR8 LR8 {{ cr.batch_skip }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;

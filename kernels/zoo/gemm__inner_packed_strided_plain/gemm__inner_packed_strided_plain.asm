{# Accumulate consecutive packed output positions, crossing channel boundaries. #}
{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    DEC LR5 1 ; SET LR11 CR0 ; SET LR15 {{ cr.batches }} ;;
    INC LR11 127 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    ADD LR7 LR3 LR3 ;;
    ADD LR9 LR7 LR3 ;;
batch:
    SET LR13 CR0 ; SET LR8 {{ cr.n }} ; SET LR6 CR0 ;;
    DEC LR6 1 ;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
    SET LR2 LR10 ; SET LR12 {{ cr.pixels }} ; SET LR4 LR13 ;;
    DEC LR2 1 ; DEC LR4 1 ;;
{% for slot in ['LR3', 'LR7', 'LR9'] %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
pixel:
    SET LR4 LR13 ; SET LR14 {{ cr.chunks }} ; INC LR6 1 ;;
    INC LR4 2 ;;
{% for slot in ['LR3', 'LR7', 'LR9'] %}
    MULT.RC.VE {{ slot }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
{% endfor %}
{% if (k + 127) // 128 <= 32 %}
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% for i in range(3) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0', 'R0') }} ;;
{% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
{% for i in range(3) %}
    {{ product('LR0', 'R0') }}{% if i < 2 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% else %} ; DEC LR14 1 ; BEQ LR14 CR1 chunk_done{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B chunk ;;
chunk_done:
{% endif %}
    DEC LR12 1 ;;
    BNE LR6 LR11 check_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
check_pixel:
    BNE LR12 CR0 pixel ;;
    ADD LR13 LR13 {{ cr.weight_stride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
{% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    ADD LR10 LR10 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;

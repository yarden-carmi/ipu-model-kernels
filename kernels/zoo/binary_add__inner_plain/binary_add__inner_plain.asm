{% macro scatter(advance=false, prefetch=false) %}
    MULT.VE LR14 CR1 0 LR14 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD12 7 {% if advance %}; ADDBI LRD12 1{% endif %} {% if prefetch %}; ADD LR4 LR4 {{ cr.column_step }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro tile_body(tag, last) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR11 CR0 ; INC LR7 1 ;;
    INC LR11 {{ ((in0_d2 - 1) % 128 + 1) if last else 128 }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR11 CR1 singleton_{{tag}} ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR11 LR6 finish_{{tag}} ;;
gather_{{tag}}:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR11 gather_{{tag}} ;;
finish_{{tag}}:
    {{ scatter(advance=true) }} ; LD.MULT R1 LR10 {{ cr.operand }} ; SET LR6 CR0 ; ADD LR4 LR4 {{ cr.column_step }} ; B gathered_{{tag}} ;;
singleton_{{tag}}:
    {{ scatter() }} ; LD.MULT R1 LR10 {{ cr.operand }} ; SET LR6 CR0 ; ADD LR4 LR4 {{ cr.column_step }} ;;
gathered_{{tag}}:
    INC LR6 128 ;;
    MULT.VE LR6 CR1 0 LR14 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.partial_tail if last else 'CR15') }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
plane:
    SET LR1 LR5 ; SET LR10 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
row:
    SET LR4 LR1 ; SET LR7 CR0 ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for t in range((in0_d2 + 127) // 128) %}
    {{ tile_body(t, loop.last) }}
{% endfor %}
{% else %}
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR11 CR0 ; INC LR7 1 ;;
    INC LR11 128 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (in0_d2 - 1) % 128 + 1 }} ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR11 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR11 LR6 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR11 gather_next ;;
finish_gather:
    {{ scatter(advance=true) }} ; LD.MULT R1 LR10 {{ cr.operand }} ; SET LR6 CR0 ; ADD LR4 LR4 {{ cr.column_step }} ; B gathered ;;
singleton:
    {{ scatter() }} ; LD.MULT R1 LR10 {{ cr.operand }} ; SET LR6 CR0 ; ADD LR4 LR4 {{ cr.column_step }} ;;
gathered:
    INC LR6 128 ; BEQ LR7 {{ cr.oc }} tail_add ;;
    MULT.VE LR6 CR1 0 LR14 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 1 ; B tile ;;
tail_add:
    MULT.VE LR6 CR1 0 LR14 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 1 ;;
{% endif %}
    ADD LR2 LR2 {{ cr.batch_advance }} ;;
    SUB LR2 LR2 {{ cr.oc }} ;;
    INC LR3 1 ; ADDBI LRD8 1 ;;
    SET LR11 LR3 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR1 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
same_chunk:
    BLT.S LR3 {{ cr.height }} row ;;
    ADD LR5 LR5 {{ cr.ic }} ; INC LR0 1 ; INC LR15 1 ;;
    SUB LR2 LR2 {{ cr.planes }} ;;
    ADD LR2 LR2 {{ cr.oc }} ;;
    SET LR6 CR0 ;;
    INC LR6 {{ in0_d1 }} ;;
    BLT.S LR15 LR6 next_plane ;;
    SET LR15 CR0 ; ADD LR2 LR2 {{ cr.planes }} ;;
    SUB LR2 LR2 {{ cr.batch_advance }} ;;
next_plane:
    SET LR6 CR0 ;;
    INC LR6 {{ in0_d0 * in0_d1 }} ;;
    BLT.S LR0 LR6 plane ;;
    HALT ;;

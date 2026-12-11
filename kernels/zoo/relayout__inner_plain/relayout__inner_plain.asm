{# Walk packed slots in output order, gathering each batch lane in place. #}
{% macro item(tag) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.batch_rows }} ;;
    ADDBI LRD6 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} {{ tag }}_not_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR11 CR0 ;;
    INC LR2 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
{{ tag }}_not_full:
{% endmacro %}
{% macro group(n, tag) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
{% for i in range(n // 127) %}    INC LR9 127 ;;{% endfor %}
{% if n % 127 %}    INC LR9 {{ n % 127 }} ;;{% endif %}
    DEC LR9 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{{ tag }}_slot:
    SET LR1 CR0 ; SET LR3 LR14 ;;
{% if in0_d0 <= 32 %}
{% for i in range(in0_d0) %}
    {{ item(tag ~ '_item_' ~ i) }}
{% endfor %}
{% else %}
{{ tag }}_batch:
    {{ item(tag ~ '_item') }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_batch }} {{ tag }}_batch ;;
{% endif %}
    ADD LR14 LR14 {{ cr.channel_chunks }} ; INC LR8 1 ; BLT.S LR8 LR9 {{ tag }}_slot ;;
{% if (n * in0_d0) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endif %}
{% set zeros = ((256 * in0_d0 + 127) // 128) - ((n * in0_d0 + 127) // 128) %}
{% if zeros %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR1 CR0 ;;
{{ tag }}_zero:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; BLT.S LR1 {{ cr.zero_limit }} {{ tag }}_zero_next ;;
    INC LR2 1 ;;
    BLT.S CR0 CR1 {{ tag }}_zero_done ;;
{{ tag }}_zero_next:
    INC LR2 1 ; BLT.S CR0 CR1 {{ tag }}_zero ;;
{{ tag }}_zero_done:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
pixel:
    SET LR14 LR15 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR13 ;;
{% if in0_d1 // 256 %}
    SET LR10 CR0 ;;
full_group:
    {{ group(256, 'full') }}
    INC LR10 1 ; BLT.S LR10 {{ cr.group_limit }} full_group ;;
{% endif %}
{% if in0_d1 % 256 %}
    {{ group(in0_d1 % 256, 'tail') }}
{% endif %}
    INC LR13 1 ; INC LR12 1 ;;
    BLT.S LR13 {{ cr.lanes }} pixel_nowrap ;;
    SET LR13 CR0 ; INC LR15 1 ;;
pixel_nowrap:
    BLT.S LR12 {{ cr.last_pixel }} pixel ;;
    HALT ;;

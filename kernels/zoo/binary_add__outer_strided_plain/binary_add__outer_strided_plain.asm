{% macro store(mask) %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR10 LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR5 1 ;;
{% endmacro %}

{# Walk channels in stored pixel order, hopping between pixels of one patch phase. #}
{% macro group(label, words, mask) %}
    SET LR12 {{ words }} ;;
{{ label }}_row:
    SET LR11 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ label }}_lane:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ; DEC LR12 1 ; BLT.S LR3 {{ cr.channel_limit }} {{ label }}_channel ;;
    ADD LR1 LR1 {{ cr.pixel_stride }} ; SET LR3 CR0 ; ADDBI LRD10 1 ;;
    SET LR2 LR1 ; SET LR9 CR0 ; BEQ LR0 LR0 {{ label }}_reload ;;
{{ label }}_channel:
    ADDBI LRD8 1 ; ADDBI LRD10 1 ;;
    BGE.S LR9 CR0 {{ label }}_check ;;
    INC LR2 1 ; SET LR9 CR0 ;;
{{ label }}_reload:
    BEQ LR12 CR0 {{ label }}_last ;;
    BLT.S LR11 CR0 {{ label }}_flush ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR0 LR0 {{ label }}_lane ;;
{{ label }}_check:
    BEQ LR12 CR0 {{ label }}_last ;;
    BGE.S LR11 CR0 {{ label }}_lane ;;
{{ label }}_flush:
    {{ store(cr.full ~ '.L') }}
    BEQ LR0 LR0 {{ label }}_row ;;
{{ label }}_last:
    {{ store(mask) }}
{% endmacro %}

batch:
    SET LR1 LR7 ; SET LR2 LR7 ; SET LR3 CR0 ;;
    SET LR9 CR0 ;;
{% if out0_d1 >= 1024 %}
    SET LR6 LR4 ;;
    DEC LR6 1 ;;
full_group:
    {{ group('full', cr.full_words, cr.full ~ '.L') }}
    DEC LR6 1 ; BLT.S CR0 LR6 full_group ;;
{% endif %}
{% if out0_d1 % 1024 %}
    {{ group('tail', cr.tail_words, cr.tail_mask ~ '.L') }}
{% if ((out0_d1 % 1024) * out0_d2 + 127) // 128 < out0_d2 * 8 %}
    SET LR12 LR14 ;;
pad:
    SET LR10 LR5 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR5 1 ; DEC LR12 1 ; BLT.S CR0 LR12 pad ;;
{% endif %}
{% endif %}
    ADD LR7 LR7 LR15 ; INC LR13 1 ; BLT.S LR13 {{ cr.batch_limit }} batch ;;
    HALT ;;

{# Gather each output row from the corresponding input column. #}
{% macro pair(prefetch, tag) %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one_lane }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one_lane }}.L ; ADD LR5 LR5 {{ cr.pitch }} {% if prefetch %}; LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_lane{% endif %} ;;
{% endmacro %}
{% macro block(tag, count, mask, n) %}
    SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;; DEC LR6 1 ;;
{% if n > 1 %}
    SET LR7 {{ count }} ;; DEC LR7 1 ;;
{{ tag }}_lane:
    {{ pair(true, tag) }}
{% endif %}
    {{ pair(false, tag) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR1 CR0 ; INC LR11 128 ;; DEC LR1 1 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR10 {{ cr.width }} ;;
column:
    SET LR5 LR3 ;;
{% if out0_d1 // 128 %}
    SET LR8 {{ cr.full_blocks }} ;;
full:
    {{ block('full', 'LR11', 'CR15.L', 128) }}
    DEC LR8 1 ; BNE LR8 CR1 full ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ block('tail', cr.tail_count, cr.tail ~ '.L', out0_d1 % 128) }}
{% endif %}
    INC LR4 1 ; DEC LR10 1 ; BEQ LR10 CR1 next_batch ;;
    BLT.S LR4 LR11 column ;;
    SET LR4 CR0 ; INC LR3 1 ; B column ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;

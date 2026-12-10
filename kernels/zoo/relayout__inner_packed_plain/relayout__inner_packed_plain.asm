{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR8 {{ count }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.stride }} ; DEC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD6 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro row(odd, tag) %}
    SET LR3 LR14 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    {% if odd %}
    {% if in0_d3 // 128 %}INC LR3 {{ in0_d3 // 128 }} ;;{% endif %}
    SET LR4 {{ cr.odd_lane }} ; SET LR5 {{ cr.odd_lane }} ; INC LR10 {{ in0_d3 % 128 }} ;;
    {% else %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    {% endif %}
{{ tag }}_width:
    SET LR2 LR3 ; SET LR15 CR0 ;;
    {% if in0_d1 // 128 %}
    INC LR15 {{ in0_d1 // 128 }} ;;
{{ tag }}_chunks:
    {{ chunk(128, cr.active, tag ~ '_full') }}
    DEC LR15 1 ;; {% if in0_d1 // 128 > 1 %}BGT.S LR15 CR0 {{ tag }}_chunks ;;{% endif %}
    {% endif %}
    {% if in0_d1 % 128 %}{{ chunk(in0_d1 % 128, cr.tail_channels, tag ~ '_tail') }}{% endif %}
    ADDBI LRD4 1 ; INC LR10 1 ; INC LR9 1 ;;
    BLT.S LR10 {{ cr.full }} {{ tag }}_nowrap ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;; INC LR3 1 ;;
{{ tag }}_nowrap:
    BLT.S LR9 {{ cr.width }} {{ tag }}_width ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;; SET LR12 CR0 ; SET LR13 CR0 ; DEC LR1 1 ;;
batch:
    SET LR14 LR13 ; SET LR11 CR0 ;;
pair:
    {{ row(false, 'even') }}
    INC LR11 1 ;; BLT.S LR11 {{ cr.height }} odd_row ;;
    B next_batch ;;
odd_row:
    {{ row(true, 'odd') }}
    ADD LR14 LR14 {{ cr.group_rows }} ; INC LR11 1 ;; BLT.S LR11 {{ cr.height }} pair ;;
next_batch:
    ADD LR13 LR13 {{ cr.input_batch }} ; INC LR12 1 ;; BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;

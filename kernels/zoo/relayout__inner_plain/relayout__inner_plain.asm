{# Walk output width, packed channel groups, channels, then batches. #}
{% macro finish(count, mask, tag) %}
    {% if count % 128 %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% set padding = (in0_d0 * 64 + 127) // 128 - (count + 127) // 128 %}
    {% if padding %}
    SET LR8 CR0 ;; INC LR8 {{ padding }} ;;
{{ tag }}_zeros:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR8 1 ; BGT.S LR8 CR1 {{ tag }}_zeros ;;
    {% endif %}
{% endmacro %}
{% if in0_d0 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;; SET LR10 CR0 ; DEC LR1 1 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
one_width:
    SET LR11 CR0 ; SET LR14 LR3 ;;
one_group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    {% if in0_d1 % 64 %}
    SET LR9 {{ cr.groups }} ;; DEC LR9 1 ;; BLT.S LR11 LR9 one_regular_count ;;
    SET LR9 CR0 ;; INC LR9 {{ in0_d1 % 64 }} ;; B one_channel ;;
one_regular_count:
    {% endif %}
    SET LR9 CR0 ;; INC LR9 64 ;;
one_channel:
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR14 LR14 {{ cr.channel_chunks }} ; INC LR12 1 ;;
    ADDBI LRD6 1 ; BLT.S LR12 LR9 one_channel ;;
    {% if in0_d1 % 64 %}
    SET LR8 {{ cr.groups }} ;; DEC LR8 1 ;; BLT.S LR11 LR8 one_store_regular ;;
    ACTIVATE.QUANTIZE identity {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;; B one_stored ;;
one_store_regular:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.regular_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
one_stored:
    INC LR11 1 ;; BLT.S LR11 {{ cr.groups }} one_group ;;
    ADDBI LRD4 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.width_loop_end }} one_continue ;; HALT ;;
one_continue:
    BLT.S CR0 LR4 one_width ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 1 ;; B one_width ;;
{% elif false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;; SET LR10 CR0 ; DEC LR1 1 ;;
fast_width:
    SET LR11 CR0 ; SET LR14 LR3 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
fast_group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;; SET LR9 CR0 ;;
    {% if in0_d1 % 64 %}
    SET LR8 {{ cr.groups }} ;; DEC LR8 1 ;; BLT.S LR11 LR8 fast_regular ;;
    INC LR9 {{ (in0_d1 - 1) % 64 + 1 }} ;; B fast_start ;;
fast_regular:
    {% endif %}
    INC LR9 64 ;;
fast_start:
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
fast_channel:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR12 1 ; BLT.S LR12 LR9 fast_channel ;;
    {% if in0_d1 % 64 %}
    SET LR8 {{ cr.groups }} ;; DEC LR8 1 ;; BLT.S LR11 LR8 fast_store_regular ;;
    ACTIVATE.QUANTIZE identity {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;; B fast_stored ;;
fast_store_regular:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.regular_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
fast_stored:
    INC LR11 1 ;; BLT.S LR11 {{ cr.groups }} fast_more ;; B fast_width_end ;;
fast_more:
    BLT.S CR0 LR4 fast_group ;;
    SET LR4 CR0 ; SET LR5 CR0 ;; INC LR14 1 ;; B fast_group ;;
fast_width_end:
    ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR10 1 ;; BLT.S LR10 {{ cr.width_loop_end }} fast_width ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;; SET LR10 CR0 ; DEC LR1 1 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
width:
    SET LR11 CR0 ; SET LR14 LR3 ;;
group:
    SET LR12 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;; SET LR13 CR0 ;;
channel:
    SET LR2 LR14 ; SET LR9 CR0 ;;
batch:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.batch_stride }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.full }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
no_store:
    BLT.S LR9 {{ cr.batches_limit }} batch ;;
    ADD LR14 LR14 {{ cr.channel_chunks }} ; INC LR12 1 ;;
    {% if in0_d1 % 64 %}
    SET LR8 {{ cr.groups }} ;; DEC LR8 1 ;; BLT.S LR11 LR8 regular_group ;;
    SET LR8 CR0 ;; INC LR8 {{ in0_d1 % 64 }} ;; BLT.S LR12 LR8 channel ;; B group_end ;;
regular_group:
    {% endif %}
    BLT.S LR12 LR15 channel ;;
group_end:
    {% if in0_d1 % 64 %}
    SET LR8 {{ cr.groups }} ;; DEC LR8 1 ;; BLT.S LR11 LR8 finish_regular ;;
    {{ finish(in0_d0 * (in0_d1 % 64), cr.single_tail, 'last') }}
    B finished_group ;;
finish_regular:
    SET LR8 CR0 ;;
    {% endif %}
    {{ finish(in0_d0 * 64, cr.regular_tail, 'regular') }}
finished_group:
    INC LR11 1 ;;
    {% if in0_d1 > 64 %}
    {% if in0_d1 % 64 %}
    BLT.S LR11 {{ cr.groups }} more_group ;; B width_end ;;
more_group:
    {% endif %}
    BLT.S LR11 {{ cr.groups }} group ;;
    {% endif %}
width_end:
    ADDBI LRD4 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.width_loop_end }} width_continue ;; HALT ;;
width_continue:
    BLT.S CR0 LR4 width ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 1 ;;
    B width ;;
    HALT ;;
{% endif %}

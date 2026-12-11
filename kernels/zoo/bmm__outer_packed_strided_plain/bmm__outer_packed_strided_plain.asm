{% macro fast_mac(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.sizes }}.H CR1 fast_start ;;
{% macro program(tag, fast) %}
{{ tag }}_start:
    SET LR7 CR0 ;;
{{ tag }}_group:
    SET LR3 CR0 ; SET LR6 LR2 ;;
{{ tag }}_head:
    SET LR4 LR1 ; SET LR5 LR3 ; SET LR14 {{ cr.limits }}.L ;;
{{ tag }}_row:
    SET LR8 CR0 ;;
{{ tag }}_tile:
    SET LR9 LR4 ; ADD LR10 LR6 LR8 ; SET LR11 LR5 ;;
    SET LR12 CR0 ; SET LR13 {{ cr.k }} ;;
    INC LR12 128 ;;
    BLT.S LR11 LR12 {{ tag }}_lane_ready ;;
    SUB LR11 LR11 LR12 ; INC LR9 1 ;;
{{ tag }}_lane_ready:
    SET LR12 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ;;
{% if fast %}
    {{ fast_mac(true) }} DEC LR13 1 ; ADD LR10 LR10 {{ cr.strides }}.H ; ADD LR9 LR9 {{ cr.strides }}.L ;;
    BEQ LR13 CR0 {{ tag }}_store ;;
    {# A load in a MAC word replaces B only after the current product.
       Count the prefetched product separately so the last MAC never loads past K. #}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; DEC LR13 1 ; BEQ LR13 CR1 {{ tag }}_last ;;
{{ tag }}_inner:
    {{ fast_mac() }} LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR10 LR10 {{ cr.strides }}.H ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.strides }}.L ; DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_inner ;;
{{ tag }}_last:
    {{ fast_mac() }} ;;
{% else %}
    INC LR12 2 ; BNE {{ cr.sizes }}.H LR12 {{ tag }}_normal ;;
    SET LR12 CR0 ; INC LR12 48 ; BEQ {{ cr.k }} LR12 {{ tag }}_paired ;;
{{ tag }}_normal:
    SET LR12 CR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ; ADD LR10 LR10 {{ cr.strides }}.H ; INC LR12 1 ;;
    BEQ LR13 CR0 {{ tag }}_store ;;
{{ tag }}_inner:
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR11 LR11 {{ cr.limits }}.L ; BLT.S LR12 {{ cr.sizes }}.H {{ tag }}_same_a ;;
    SET LR12 CR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; SUB LR11 LR11 {{ cr.width }}.H ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{{ tag }}_same_a:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR13 1 ; ADD LR10 LR10 {{ cr.strides }}.H ; INC LR12 1 ; BNE LR13 CR1 {{ tag }}_inner ;;
    B {{ tag }}_store ;;
{{ tag }}_paired:
    ADD LR10 LR10 {{ cr.strides }}.H ; ADD LR9 LR9 {{ cr.strides }}.L ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR11 LR11 {{ cr.limits }}.L ; DEC LR13 2 ; ADD LR10 LR10 {{ cr.strides }}.H ;;
{{ tag }}_pair_second:
    BEQ LR13 CR0 {{ tag }}_pair_last ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; SUB LR11 LR11 {{ cr.limits }}.L ; ADD LR9 LR9 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR10 LR10 {{ cr.strides }}.H ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR11 LR11 {{ cr.limits }}.L ; DEC LR13 2 ; ADD LR10 LR10 {{ cr.strides }}.H ; B {{ tag }}_pair_second ;;
{{ tag }}_pair_last:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR8 1 ;;
    INC LR7 1 ;;
    BLT.S LR8 {{ cr.strides }}.H {{ tag }}_tile ;;
    ADD LR5 LR5 {{ cr.sizes }}.L ; DEC LR14 1 ;;
    BEQ LR14 CR0 {{ tag }}_next_head ;;
    BLT.S LR5 {{ cr.limits }}.L {{ tag }}_row ;;
    SUB LR5 LR5 {{ cr.limits }}.L ; ADD LR4 LR4 {{ cr.aplane }} ;;
    B {{ tag }}_row ;;
{{ tag }}_next_head:
    INC LR3 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    BLT.S LR3 {{ cr.sizes }}.L {{ tag }}_head ;;
    ADD LR1 LR1 {{ cr.agroup }} ; ADD LR2 LR2 {{ cr.bgroup }} ; BNE LR7 LR15 {{ tag }}_group ;;
    HALT ;;
{% endmacro %}
{{ program('generic', false) }}
{{ program('fast', true) }}

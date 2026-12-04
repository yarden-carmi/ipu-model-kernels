{# Rotate complete rows, preserving the original quantization grid.  Only
   the odd head needs a copy.  Pipeline the first load of the next row. #}
{% macro rotate(src, dst, count, qf, label) %}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ src }} LR0 ; SET LR4 {{ count }} ; SET LR5 LR12 ;;
    DEC LR4 2 ; BLT.S {{ count }} LR13 {{ label }}_last ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ src }} LR1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.ds }}.H {{ qf }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 {{ cr.anchor_gain }} 0 LR0 {{ cr.ds }}.H {{ qf }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ qf }}.L {{ dst }} LR5 ; INC LR5 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ src }} LR0 ; BLT.S LR3 LR4 {{ label }} ;;
{{ label }}_last:
    LD.MULT.CYCLIC LR3 {{ src }} LR1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.ds }}.H {{ qf }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 {{ cr.anchor_gain }} 0 LR0 {{ cr.ds }}.H {{ qf }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ qf }}.L {{ dst }} LR3 ;;
{% endmacro %}

{% macro dot(slot) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;
{% endmacro %}

{# LR7 points to the loaded key.  The full-tile last word uses -1
   both for lane 127 and to seed the following tile. #}
{% macro head(a, slot, tag, next) %}
    SUB LR5 LR3 {{ cr.ac }} ; SET LR6 {{ cr.mlimit }} ; ADD LR9 LR4 {{ cr.fullend }} ;;
{{ tag }}_row:
    LD.MULT R0 LR5 {{ a }} ; ADD LR5 LR5 {{ cr.ac }} ; SET LR7 LR4 ; SET LR8 LR12 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BLT.S {{ cr.fullend }} CR0 {{ tag }}_tail ;;
{{ tag }}_full:
    {{ dot(slot) }} LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.bstep_limit }}.L ; INC LR8 1 ; BLT.S LR8 {{ cr.bstep_limit }}.H {{ tag }}_full ;;
    {{ dot(slot) }} LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.bstep_limit }}.L ; SET LR8 LR12 ; {{ store(cr.ds ~ '.H') }} BLT.S LR7 LR9 {{ tag }}_full ;;
{{ tag }}_tail:
    BLT.S LR11 LR12 {{ tag }}_last ;;
{{ tag }}_partial:
    {{ dot(slot) }} LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.bstep_limit }}.L ; INC LR8 1 ; BLT.S LR8 LR11 {{ tag }}_partial ;;
{{ tag }}_last:
    {{ dot(slot) }} INC LR8 1 ; {{ store(cr.headtail ~ '.H') }} DEC LR6 1 ; BLT.S CR0 LR6 {{ tag }}_row ;;
    {{ next }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR1 ;;
    INC LR1 128 ; INC LR2 64 ; DEC LR12 1 ;;
    INC LR13 1 ;;
    SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.a }} LR14 ;;
    INC LR10 128 ; SET LR8 CR0 ;;
    INC LR10 128 ; LD.MULT.CYCLIC LR14 {{ cr.a }} LR10 ; SET LR7 CR0 ; SET LR6 CR0 ;;
    {{ rotate(cr.in0, cr.a, 'LR14', cr.qf_in0, 'rotate_a') }}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR10 CR0 ;;
    DEC LR12 1 ; INC LR13 64 ; DEC LR10 1 ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 LR1 ; SET LR4 LR2 ; SET LR14 CR0 ;;
pair:
    {{ head(cr.in0, 'LR0', 'even', 'BEQ LR14 ' ~ cr.headtail ~ '.L batch_end') }}
    INC LR14 1 ;;
    {{ head(cr.a, 'LR13', 'odd', 'BEQ LR14 ' ~ cr.headtail ~ '.L batch_end') }}
    INC LR14 1 ; INC LR3 1 ; INC LR4 1 ; B pair ;;
batch_end:
    DEC LR15 1 ; BLE.S LR15 CR1 done ;;
    SUB LR3 LR3 LR1 ; SUB LR4 LR4 LR2 ;;
    SUB LR1 LR5 LR3 ; SUB LR2 LR7 LR4 ;;
    ADD LR1 LR1 {{ cr.ac }} ; ADD LR2 LR2 {{ cr.bstep_limit }}.L ; B batch ;;
done:
    HALT ;;

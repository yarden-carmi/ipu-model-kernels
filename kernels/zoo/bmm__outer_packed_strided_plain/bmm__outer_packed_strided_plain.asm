{# Unpack the two interleaved A vectors into rows. #}
{% macro indices(lo, hi) %}
    SET {{ lo }} CR0 ; SET {{ hi }} CR0 ;;
{% for byte in range(3,-1,-1) %}
{% if byte != 3 %}
{% for bit in range(8) %}
    ADD {{ lo }} {{ lo }} {{ lo }} ; ADD {{ hi }} {{ hi }} {{ hi }} ;;
{% endfor %}
{% endif %}
    INC {{ lo }} {{ byte }} ; INC {{ hi }} {{ byte+4 }} ;;
{% endfor %}
{% endmacro %}
    {{ indices('LR6','LR7') }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.pairheads }}.L ;;
unpack_a:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR6 ; SET LR9 LR7 ;;
{% for i in range((m+7)//8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; {% if i %}ADDBI LRD8 8 ; ADDBI LRD10 8 ;{% else %}SET LR10 LR6 ; SET LR11 LR7 ;{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.a }} LR2 ; SET LR8 LR6 ; SET LR9 LR7 ;;
    INC LR2 1 ; SET LR10 LR6 ; SET LR11 LR7 ;;
    ADDB LRD8 {{ cr.mk }}.L ;;
{% for i in range((m+7)//8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; {% if i %}ADDBI LRD8 8 ; ADDBI LRD10 8 ;{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.a }} LR2 ; INC LR1 1 ; DEC LR3 1 ;;
    INC LR2 1 ; BNE LR3 CR0 unpack_a ;;

{# Gather one query into a vector, then compute each dot without a
   quantized intermediate product. #}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 {{ cr.pairheads }}.H ;;
head:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
row:
    SET LR7 LR1 ; SET LR9 LR6 ; SET LR12 {{ cr.lasts }}.L ; LD.MULT R0 LR1 {{ cr.a }} ;;
gather:
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.outpartial }}.H ; INC LR7 1 ; INC LR9 1 ; DEC LR12 1 ; LD.MULT R0 LR7 {{ cr.a }} ; BNE LR12 CR1 gather ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.outpartial }}.H ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR10 CR0 ; SET LR11 LR2 ; SET LR12 {{ cr.nstep }}.L ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
column:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.full }}.H ; ADD LR11 LR11 {{ cr.nstep }}.H ; INC LR10 1 ; DEC LR12 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; BNE LR12 CR1 column ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.full }}.H ; INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outpartial }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.lasts }}.H row ;;
    INC LR1 64 ; ADD LR3 LR3 {{ cr.mk }}.H ; DEC LR5 1 ; BEQ LR5 CR1 done ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR3 LR6 head ;;
    DEC LR3 128 ; INC LR2 1 ; B head ;;
done:
    HALT ;;

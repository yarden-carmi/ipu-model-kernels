{% macro mac(i, fin=false) %}
{%- if fin and i == 127 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{%- else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1{% if fin %} ; BEQ LR3 {{ cr.kend }} final_last{% else %}{% if i == 1 %} ; INC LR7 1{% elif i == 125 %} ; DEC LR5 1{% elif i == 127 %} ; BNE LR5 CR0 chunk{% endif %}{% endif %} ;;
{%- endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 {{ cr.d0m1 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR8 {{ cr.Cm1 }} ;;
    INC LR8 2 ;;
d0_start:
    SET LR9 {{ cr.nm1 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 1 ; INC LR7 1 ; SET LR13 CR0 ;;
out_start:
    LD.MULT R0 LR7 {{ cr.w }} ; ADD LR4 LR2 LR13 ; SET LR5 {{ cr.Cm1 }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 final ;;
chunk:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ;;
{% for i in range(32) %}
    {{ mac(i * 4) }}{{ mac(i * 4 + 1) }}{{ mac(i * 4 + 2) }}{{ mac(i * 4 + 3) }}
{% endfor %}
final:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ; BLT.S {{ cr.kend }} LR12 final_last ;;
{% for i in range(32) %}
    {{ mac(i * 4, true) }}{{ mac(i * 4 + 1, true) }}{{ mac(i * 4 + 2, true) }}{{ mac(i * 4 + 3, true) }}
{% endfor %}
    B final_done ;;
final_last:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
final_done:
    BNE LR13 {{ cr.tlast }} out_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 {{ cr.batch }} ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; SET LR7 LR6 ; B out_start ;;

{% macro weight(reg) %}LD.MULT {{ reg }} LR4 {{ cr.w }} ; INC LR4 1{% endmacro %}
{% macro input() %}LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; ADD LR13 LR13 {{ cr.pitch }}{% endmacro %}
{% macro mul(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10{% endmacro %}
fork:
    SET LR12 {{ cr.d0m1 }} ; SET LR15 CR0 ;;
    INC LR15 126 ;;
batch:
    SET LR1 CR0 ; SET LR11 {{ cr.nm1 }} ;;
    DEC LR1 1 ;;
channel:
    SET LR3 LR2 ; SET LR9 {{ cr.pitch }} ;;
token_block:
    SET LR4 LR1 ; SET LR13 LR3 ; SET LR7 {{ cr.Cm1 }} ;;
    {{ weight('R0') }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ weight('R0') }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
weight_block:
    {{ weight('R0') }} ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {{ weight('R1') }} ; INC LR6 127 ; SET LR8 LR15 ; BNE LR7 CR0 reduce ;;
    SET LR8 {{ cr.tlast }} ; BLT.S {{ cr.tlast }} CR0 last ;;
reduce:
    {{ mul('LR5') }} ; INC LR6 1 ;;
    {{ mul('LR6') }} ; {{ input() }} ; INC LR5 1 ; BLT.S LR5 LR8 reduce ;;
last:
    {{ mul('LR5') }} ; INC LR6 1 ; BEQ LR7 CR0 finish ;;
    {{ mul('LR6') }} ; {{ input() }} ; DEC LR7 1 ; B weight_block ;;
finish:
    {{ mul('LR6') }} ; DEC LR9 1 ; BEQ LR9 CR1 tail ;;
    {{ store(cr.full) }} ; INC LR3 1 ; B advance ;;
tail:
    {{ store(cr.tail) }} ;;
advance:
    INC LR10 1 ; BNE LR9 CR0 token_block ;;
    SET LR1 LR4 ; DEC LR11 1 ;;
    BNE LR11 CR0 channel ;;
    ADD LR2 LR2 {{ cr.batch }} ; DEC LR12 1 ;;
    BNE LR12 CR0 batch ;;
    HALT ;;

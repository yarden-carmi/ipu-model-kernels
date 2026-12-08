{% if in0_d1 == 64 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 {{ cr.d0m1 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; INC LR12 {{ in0_d1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
d0_packed:
    SET LR9 {{ cr.nm1 }} ; SET LR7 CR0 ;;
    INC LR7 1 ;;
packed_out:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR4 LR2 ; SET LR5 CR0 ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
{% macro packed_block(count, label) %}
    LD.MULT R0 LR7 {{ cr.w }} ;;
    INC LR7 1 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ;;
{% if count // 2 > 0 %}
    INC LR5 {{ count // 2 - 1 }} ;;
{{ label }}:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ;;
    MULT.RC.VE LR12 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR0 {{ label }} ;;
{% endif %}
{% if count % 2 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ;;
{% endif %}
{% endmacro %}
{% if k // 128 %}
    SET LR6 CR0 ;;
    INC LR6 {{ k // 128 - 1 }} ;;
packed_chunks:
    {{ packed_block(128, 'packed_pairs') }}
    DEC LR6 1 ; BNE LR6 CR0 packed_chunks ;;
{% endif %}
{% if k % 128 %}
    {{ packed_block(k % 128, 'packed_tail_pairs') }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR0 packed_out ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_packed ;;
    HALT ;;
{% else %}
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
    BNE LR13 {{ cr.tlast }} out_full ;;
    B out_tail ;;
final_last:
{% for i in range(3) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i < 2 %} ; INC LR3 1{% else %} ; BNE LR13 {{ cr.tlast }} out_full{% endif %} ;;
{% endfor %}
out_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; SET LR7 LR6 ; B out_start ;;
{% endif %}

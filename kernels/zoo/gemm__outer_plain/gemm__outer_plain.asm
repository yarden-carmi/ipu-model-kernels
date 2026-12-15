{% macro stores(ds) %}
    SET LR15 LR10 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR15 1 ;;
{% set block = out1_d3 * ((out0_d1 + 127) // 128) %}
{% set repeats = out1_d1 // (n // out1_d3) %}
{% for j in range((block + 127) // 128) %}
    INC LR4 {{ [128, block - j * 128] | min }} ;;
{% endfor %}
{{ ds }}_map:
    BLT.S LR15 LR4 {{ ds }}_mapped ;;
    SUB LR15 LR15 LR4 ;;
{% for j in range((block * repeats + 127) // 128) %}
    INC LR3 {{ [128, block * repeats - j * 128] | min }} ;;
{% endfor %}
    B {{ ds }}_map ;;
{{ ds }}_mapped:
    ADD LR15 LR15 LR3 ;;
{% for i in range(out1_d1 // (n // out1_d3)) %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr[ds] }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR15 ;;
{% if not loop.last %}
{% for j in range((block + 127) // 128) %}
    INC LR15 {{ [128, block - j * 128] | min }} ;;
{% endfor %}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(i, fin=false, branch=true) %}
{%- if fin and i == 127 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{%- else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1{% if fin %} ; BEQ LR3 LR15 final_last{% else %}{% if i == 1 %} ; INC LR7 1{% elif i == 125 %} ; DEC LR5 1{% elif i == 127 and branch %} ; BNE LR5 CR0 chunk{% endif %}{% endif %} ;;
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
    {% if bias %}LD.MULT R0 LR7 {{ cr.w }} ; {% endif %}ADD LR4 LR2 LR13 ; SET LR5 {{ cr.Cm1 }} ;;
{% if bias %}
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 final ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 final ;;
{% endif %}
chunk:
{% for group in range(2 if ((k - 1) // 128) % 2 == 0 and k > 128 else 1) %}
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ;;
{% for i in range(32) %}
    {{ mac(i * 4, false, loop.last and group == (1 if ((k - 1) // 128) % 2 == 0 and k > 128 else 0)) }}{{ mac(i * 4 + 1) }}{{ mac(i * 4 + 2) }}{{ mac(i * 4 + 3, false, group == (1 if ((k - 1) // 128) % 2 == 0 and k > 128 else 0)) }}
{% endfor %}
{% endfor %}
final:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ; SET LR15 CR0 ;;
    INC LR15 {{ (k - 1) % 128 }} ;;
    DEC LR15 2 ; BLT.S LR15 LR12 final_last ;;
{% for i in range(32) %}
    {{ mac(i * 4, true) }}{{ mac(i * 4 + 1, true) }}{{ mac(i * 4 + 2, true) }}{{ mac(i * 4 + 3, true) }}
{% endfor %}
    BNE LR13 {{ cr.tlast }} out_full ;;
    B out_tail ;;
final_last:
{% set last_count = [3, (k - 1) % 128 + 1] | min %}
{% for i in range(last_count) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i < last_count - 1 %} ; INC LR3 1{% else %} ; BNE LR13 {{ cr.tlast }} out_full{% endif %} ;;
{% endfor %}
out_tail:
    {{ stores('tail') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    {{ stores('full') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; SET LR7 LR6 ; B out_start ;;

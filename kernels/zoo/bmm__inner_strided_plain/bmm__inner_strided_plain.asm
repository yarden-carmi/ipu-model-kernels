{% set tiles = (s2_n + 127) // 128 %}
{% set pack = 128 // s0_m %}
{% set full = cr.width ~ '.L' %}
{% set tail = cr.width ~ '.H' %}
{% set one = cr.control ~ '.L' %}
{% set eq = cr.control ~ '.H' %}
{% set aq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro number(reg, n) %}
{% if n > 255 %}
    {{ number(reg, n // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if n % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
{% if n %}    INC {{ reg }} {{ n }} ;;{% endif %}
{% endif %}
{% endmacro %}
{% macro lut(table) %}
    SUB LR13 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ aq }} ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_next() -%}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 LR14 ; INC LR9 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {{ number('LR6', s0_b) }}
    {{ number('LR11', tiles-1) }}
    {{ number('LR12', 128) }}
    {{ number('LR14', tiles) }}
    SET LR15 CR0 ;;
head:
    SET LR4 LR14 ;;
    {{ number('LR5', s0_m) }}
query:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR0 ; SET LR10 LR3 ;;
    INC LR10 {{ s0_k-3 }} ;;
tile:
    ADD LR8 LR2 LR7 ; SUB LR9 LR3 CR1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ; {{ load_next() }} ;;
reduce:
    {{ mac() }} ; {{ load_next() }} ; BLT.S LR9 LR10 reduce ;;
    BEQ LR7 LR11 tail_dot ;;
    {{ mac() }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ aq }} {{ cr.logits }} LR7 ;;
    INC LR7 1 ; B tile ;;
tail_dot:
    {{ mac() }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ aq }} {{ cr.logits }} LR7 ;;

    # The scalar factor is one. Find the max of the stored logits, excluding padding.
    LD.MULT R0 LR0 {{ cr.logits }} ; SET LR13 CR0 ;;
{% for t in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ aq }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} ;
{% if loop.last %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ aq }} {{ cr.exps }} LR14 ;;
{% else %}
    LD.MULT R0 LR13 {{ cr.logits }} ; INC LR13 1 ;;
{% endif %}
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR14 {{ cr.exps }} ; SET LR13 CR0 ;;
    LD.MULT R0 LR13 {{ cr.logits }} ;;
{% for t in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 {{ cr.main }} 0 LR0 {{ ds }} {{ aq }} ; ACC.ADD.FIRST ;;
    MULT.EE LR12 {{ cr.main }} 0 LR0 {{ ds }} {{ aq }} ; ACC.SUB ;;
    MULT.EE LR12 {{ cr.correction }} 0 LR0 {{ ds }} {{ aq }} ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.correction }} 0 LR0 {{ ds }} {{ aq }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ eq }} {{ cr.exps }} LR13 ;;
{% if not loop.last %}
    LD.MULT R0 LR13 {{ cr.logits }} ; INC LR13 1 ;;
{% endif %}
{% endfor %}

    {{ lut(cr.lut_reciprocal) }}
    LD.MULT R0 LR0 {{ cr.exps }} ; SET LR13 CR0 ;;
{% for t in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ eq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} ;
{% if loop.last %}
    ACTIVATE.QUANTIZE reciprocal {{ one }} {{ eq }} {{ cr.exps }} LR14 ;;
{% else %}
    LD.MULT R0 LR13 {{ cr.exps }} ; INC LR13 1 ;;
{% endif %}
{% endfor %}
    LD.MULT R1 LR14 {{ cr.exps }} ; SET LR13 CR0 ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR0 ;;
{% for t in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ eq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ eq }} {{ cr.logits }} LR4 ; INC LR4 1
{% if not loop.last %}
    ; LD.MULT.CYCLIC LR13 {{ cr.exps }} LR0 ; INC LR13 1
{% endif %} ;;
{% endfor %}
    INC LR4 1 ; INC LR3 {{ s0_k }} ;;
    BLT.S LR3 LR12 next_query ;;
    INC LR1 1 ; SET LR3 CR0 ;;
next_query:
    DEC LR5 1 ; BNE LR5 CR1 query ;;
    # Pack neighboring tokens across the query lanes of a single head.
    SET LR7 CR0 ; SET LR8 LR14 ; SET LR9 CR0 ;;
    {{ number('LR10', s2_n-1) }}
packed_row:
    SUB LR4 LR0 CR1 ;;
{% if pack > 32 %}
    {{ number('LR5', pack) }}
packed_token:
{% endif %}
{% macro token(i) %}
    LD.MULT R0 LR8 {{ cr.logits }} ; SET LR13 LR8 ;;
{% for m in range(s0_m) %}
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ eq }} ; AGG.SUM.FIRST LR4 {{ one }} ; INC LR4 1
{% if not loop.last %}    ; ADD LR13 LR13 LR14 ; LD.MULT R0 LR13 {{ cr.logits }}{% endif %} ;;
{% endfor %}
    INC LR9 1 ; INC LR7 1 ; BEQ LR7 LR10 packed_tail ;;
{% if 128 % pack or i == pack-1 or pack > 32 %}
    BLT.S LR9 LR12 packed_progress_{{ i }} ;;
    SET LR9 CR0 ; INC LR8 1 ;;
packed_progress_{{ i }}:
{% endif %}
{% endmacro %}
{% if pack <= 32 %}
{% for i in range(pack) %}{{ token(i) }}{% endfor %}
{% else %}
    {{ token(0) }}
    DEC LR5 1 ; BNE LR5 CR1 packed_token ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_width }}.L {{ oq }} {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; B packed_row ;;
packed_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_width }}.H {{ oq }} {{ cr.out0 }} LR15 ;;
    INC LR15 1 ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    {{ number('LR9', in1_d3 * tiles) }}
    ADD LR2 LR2 LR9 ; B head ;;
done:
    HALT ;;

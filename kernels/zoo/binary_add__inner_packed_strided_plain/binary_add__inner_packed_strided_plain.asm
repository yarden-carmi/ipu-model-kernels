// Traverse the output in C,B,A order. The strided input view maps that
// traversal to consecutive stored elements, skipping only plane padding.
{% set A = out0_d0 %}
{% set B = out0_d1 %}
{% set plane = in0_d1 * in0_d2 %}
{% set packed = A * 64 %}
{% set last = A * ((B - 1) % 64 + 1) %}
{% set group_rows = (packed + 127) // 128 %}
{% macro store(ds, ptr='LR4') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds if '.' in ds else ds ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}
{%- endmacro %}
{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; {{ store(cr.full) }} {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} row{% endif %} ;;
{% endmacro %}
{% macro load_count(reg, value) %}
    SET {{ reg }} CR0 ; INC {{ reg }} {{ value // 65536 }} ;;
    {% for byte in [256, 1] %}
        {% if value >= byte %}
            {% for bit in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
            INC {{ reg }} {{ (value // byte) % 256 }} ;;
        {% endif %}
    {% endfor %}
{% endmacro %}
{% macro scalar_group(label, active, ds) %}
    {{ load_count('LR10', active) }}
    {{ load_count('LR15', group_rows) }}
{{ label }}_row:
    SET LR6 CR0 ; SET LR5 CR0 ; LD.MULT R1 LR4 {{ cr.in1 }} ;;
    INC LR5 128 ; BEQ LR10 CR0 {{ label }}_zero ;;
{{ label }}_lane:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR5 1 ; DEC LR10 1 ;;
    INC LR6 1 ; BNE LR3 {{ cr.plane }} {{ label }}_carry ;;
    SET LR3 CR0 ; SET LR2 {{ cr.width }}.L ;;
{{ label }}_carry:
    BLT.S LR2 {{ cr.width }}.L {{ label }}_check ;;
    SET LR2 CR0 ; INC LR1 1 ;;
{{ label }}_check:
    BEQ LR6 {{ cr.width }}.L {{ label }}_full ;;
    BNE LR10 CR0 {{ label }}_lane ;;
    {{ store(ds) }} ; B {{ label }}_next ;;
{{ label }}_full:
    {{ store(cr.full) }} ; B {{ label }}_next ;;
{{ label }}_zero:
    {{ store(cr.one ~ '.H') }} ;;
{{ label }}_next:
    INC LR4 1 ; DEC LR15 1 ; BNE LR15 CR0 {{ label }}_row ;;
{% endmacro %}

{% if plane % 128 == 0 and packed % 128 == 0 and last == packed %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if out0_d2 * ((B + 63) // 64) * group_rows > 1 %}
row:
    {{ add_row(true) }}
    {% endif %}
    {{ add_row(false) }}
{% elif plane % 128 == 0 and A * B == 64 and group_rows == 2 and out0_d2 % 2 == 0 %}
    INC LR2 64 ;;
row_pair:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR1 1 ;;
    {% for offset in ['LR0', 'LR2'] %}
        MULT.RC.VE {{ offset }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
        MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR7 LR4 ; INC LR4 1 ; {{ store(cr.tail, 'LR7') }} ;;
        {{ store(cr.one ~ '.H') }} ;;
        INC LR4 1 ;;
        {% if loop.first %}LD.MULT R0 LR4 {{ cr.in1 }} ;;{% else %}BLT.S LR4 {{ cr.rows }} row_pair ;;{% endif %}
    {% endfor %}
{% else %}
column:
    {% if B > 64 %}
    SET LR12 {{ cr.groups }} ; DEC LR12 1 ;;
regular:
    {{ scalar_group('regular', packed, cr.width ~ '.H') }}
    DEC LR12 1 ; BNE LR12 CR0 regular ;;
    {% endif %}
    {{ scalar_group('tail', last, cr.tail) }}
    BLT.S LR4 {{ cr.rows }} column ;;
{% endif %}
    HALT ;;

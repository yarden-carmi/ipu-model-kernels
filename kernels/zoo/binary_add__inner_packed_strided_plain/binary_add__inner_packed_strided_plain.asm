// Add in output order. The first input's view advances by A*B stored
// elements along C; the second input advances by B lanes within a C pair.
{% set A = out0_d0 %}
{% set B = out0_d1 %}
{% set C = out0_d2 %}
{% set stride = A * B %}
{% set padding = (-in0_d1 * in0_d2) % 128 %}
{% set pair_rows = (2 * B + 127) // 128 %}
{% set aligned = not (stride % 128 or padding or B % 128 or C % 2) and stride // 128 <= 255 and B // 128 <= 255 %}

{% macro advance(reg, amount) %}
    {% if amount <= 255 %}
        INC {{ reg }} {{ amount }} ;;
    {% else %}
        SET LR3 CR0 ;;
        INC LR3 {{ amount // 65536 }} ;;
        {% for bit in range(16) %}
        ADD LR3 LR3 LR3 ;;
        {% if (amount // (2 ** (15 - bit))) % 2 %}INC LR3 1 ;;{% endif %}
        {% endfor %}
        ADD {{ reg }} {{ reg }} LR3 ;;
    {% endif %}
{% endmacro %}

{% macro add_row(prefetch_odd=false, already_loaded=false) %}
    {% if not already_loaded %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR6 1 ; DEC LR10 1 ;;
    {% endif %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} {% if prefetch_odd %}; INC LR1 {{ stride // 128 }}{% endif %}{% if already_loaded %}; INC LR6 1 ; DEC LR10 1{% endif %} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L {% if prefetch_odd %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 {{ B // 128 }}{% endif %} ;;
{% endmacro %}

{% macro advance_view(label) %}
    {% if stride // 128 %}{{ advance('LR1', stride // 128) }}{% endif %}
    {% if stride % 128 %}INC LR2 {{ stride % 128 }} ;;{% endif %}
    {% if padding %}
    {{ advance('LR15', stride) }}
    BLT.S LR15 {{ cr.plane }} {{ label }}_plane ;;
    SUB LR15 LR15 {{ cr.plane }} ; INC LR2 {{ padding }} ;;
{{ label }}_plane:
    {% endif %}
    {% if stride % 128 or padding %}
{{ label }}_carry:
    BLT.S LR2 {{ cr.width }}.L {{ label }}_ready ;;
    DEC LR2 128 ; INC LR1 1 ; B {{ label }}_carry ;;
{{ label }}_ready:
    {% endif %}
{% endmacro %}

{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% endmacro %}

batch:
    SET LR8 LR11 ; SET LR9 CR0 ; SET LR12 CR0 ;;
batch_start_carry:
    BLT.S LR8 {{ cr.width }}.L batch_start_ready ;;
    DEC LR8 128 ; INC LR9 1 ; B batch_start_carry ;;
batch_start_ready:
    SET LR14 {{ cr.width }}.L ;;
row:
    SET LR1 LR9 ; SET LR2 LR8 ; SET LR4 LR13 ;;
    SET LR5 LR14 ; SET LR10 {{ cr.tail }}.H ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% if padding %}
    SET LR15 LR8 ; SET LR3 LR9 ;;
view_start:
    BEQ LR3 CR0 view_ready ;;
    INC LR15 128 ; DEC LR3 1 ; B view_start ;;
view_ready:
{% endif %}
{% if C >= 2 %}
pair:
    {% if C % 2 %}BEQ LR10 CR1 singleton ;;{% endif %}
    {% if aligned %}
    {{ add_row(true) }}
    {{ add_row(false, true) }}
    {% else %}
    {{ add_row() }}
    {{ advance_view('even') }}
    {% if B // 128 or B % 128 %}
    {% if B // 128 %}INC LR4 {{ B // 128 }}{% else %}NOP{% endif %}{% if B % 128 %} ; INC LR5 {{ B % 128 }}{% endif %} ;;
    {% endif %}
    {% if B % 128 %}
    SET LR3 LR5 ;;
    DEC LR3 128 ;;
    BLT.S LR3 {{ cr.width }}.L in1_odd_ready ;;
    DEC LR5 128 ; INC LR4 1 ;;
in1_odd_ready:
    {% endif %}
    {{ add_row() }}
    {% endif %}
    {% if C >= 128 %}BEQ LR6 {{ cr.width }}.H full_row ;;{% endif %}
    {% if C % 128 %}BEQ LR10 CR0 tail_row ;;{% endif %}
next_pair:
    {% if aligned %}
    INC LR1 {{ stride // 128 }} ; INC LR4 {{ B // 128 }} ; B pair ;;
    {% else %}
    {{ advance_view('odd') }}
    {% if B % 128 %}
    BGE.S LR5 LR14 no_odd_carry ;;
    DEC LR4 1 ;;
no_odd_carry:
    {% endif %}
    {{ advance('LR4', pair_rows - B // 128) }}
    SET LR5 LR14 ; B pair ;;
    {% endif %}
{% endif %}
{% if C % 2 %}
singleton:
    {{ add_row() }}
{% endif %}
{% if C % 128 %}
tail_row:
    {{ store(cr.tail) }}
    B row_done ;;
{% endif %}
{% if C >= 128 %}
full_row:
    {{ store(cr.full) }}
    BNE LR10 CR0 next_pair ;;
{% endif %}
row_done:
    INC LR12 1 ; INC LR14 1 ;;
    BGE.S LR12 {{ cr.out0_d1 }} batch_done ;;
    {{ advance('LR8', A) }}
start_carry:
    BLT.S LR8 {{ cr.width }}.L start_ready ;;
    DEC LR8 128 ; INC LR9 1 ; B start_carry ;;
start_ready:
    SET LR3 LR14 ;;
    DEC LR3 128 ;;
    BLT.S LR3 {{ cr.width }}.L row ;;
    DEC LR14 128 ; INC LR13 1 ; B row ;;
batch_done:
    INC LR11 1 ; ADD LR13 LR13 {{ cr.batch_step }} ;;
    BLT.S LR11 {{ cr.out0_d0 }} batch ;;
    HALT ;;

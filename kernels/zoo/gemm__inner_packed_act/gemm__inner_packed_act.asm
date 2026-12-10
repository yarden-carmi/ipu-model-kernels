{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% set run = (2*w + 127)//128 %}
{% set vector = w % 8 == 0 and 32 < w < 64 and h % 4 == 0 %}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro bias(op, slot, ds=none) %}
    LD.MULT.CYCLIC LR9 {{cr.coeff}} {{slot}} ; INC LR9 1 ;;
    {% for part in range(3) %}
    MULT.RC.VE {{slot}} CR1 0 LR0 {{f}} {{q}} ; {{op}}{% if not loop.last %} ; LD.MULT.CYCLIC LR9 {{cr.coeff}} {{slot}} ; INC LR9 1{% elif ds is not none %} ; {{store(ds)}}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1
{% endmacro %}
{% if vector %}
{# Two adjacent packed input rows cover the first output row. Shift the
   second cyclic window to its destination lanes, with zero prefix weights. #}
{# The final MAC can prefetch the next channel's first input row. The branch
   compares the old counter against k-2, leaving one peeled tap. #}
{% macro next_input(tag) -%}
    ADD LR12 LR12 {{cr.pitch}} ; INC LR10 1 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ; BLT.S LR10 LR8 {{tag}}_channel
{%- endmacro %}
{% macro tap(tag, head, prefetch) %}
    {% if head %}LD.MULT.CYCLIC LR12 {{cr.in0}} LR1 ; INC LR12 1 ;;{% endif %}
    LD.MULT R0 LR9 {{cr.coeff}} ; INC LR9 {{1 if head else 2}} ;;
    {% for part in range(3) %}
    MULT.RC.VV {{'LR0' if head else 'LR6'}} R0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if head or not loop.last %} ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR9 {{1 if head else 2}}{% endif %}{% if head and loop.first %} ; DEC LR12 1{% endif %}{% if not head and loop.last %} ; {% if prefetch %}{{next_input(tag)}}{% else %}INC LR9 1{% endif %}{% endif %} ;;
    {% if head %}
    MULT.RC.VV LR6 R0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if not loop.last %} ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR9 1{% elif prefetch %} ; {{next_input(tag)}}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro dot(tag, head) %}
    SET LR9 LR4 ; SET LR12 LR2 ; SET LR10 CR0 ;;
    DEC LR9 {{1 if head else 2}}{% if not head %} ; INC LR12 1{% endif %} ; MULT.RC.VE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
    {% if k > 1 %}
{{tag}}_channel:
    {{tap(tag, head, true)}}
    {% endif %}
    {# Peel the final channel so the prefetch cannot run beyond the plane. #}
    {{tap(tag, head, false)}}
    {{bias('ACC.ADD', 'LR0', cr.full if head else cr.tail)}}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 {{cr.k}} ; SET LR14 CR0 ;;
    INC LR1 128 ; INC LR6 {{128-2*w}} ;;
    INC LR14 {{h//4}} ; DEC LR8 2 ;;
    DEC LR3 1 ;;
channel:
    SET LR2 CR0 ; SET LR15 LR14 ;;
group_loop:
    {{dot('head', true)}}
    {{dot('tail', false)}}
    INC LR2 2 ; DEC LR15 1 ;;
    BGT.S LR15 CR0 group_loop ;;
    ADD LR4 LR4 {{cr.coeffstep}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.n}} channel ;;
{% else %}
{# Unaligned packs use the scalar addressing path, including 1x1 planes. #}
{% macro row(r, tag) %}
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR11 LR2 ;;
    INC LR11 {{ (r//2)*run + ((r%2)*w)//128 }} ; INC LR6 {{ ((r%2)*w)%128 }} ;;
{{tag}}_pixel:
    SET LR9 LR4 ; SET LR10 CR0 ; SET LR12 LR11 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{f}} {{q}} ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; DEC LR9 1 ;;
{{tag}}_channel:
    LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    {% for part in range(3) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{f}} {{q}} ; AGG.SUM LR7 {{cr.one}}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1{% else %} ; ADD LR12 LR12 {{cr.pitch}} ; INC LR10 1{% endif %} ;;
    {% endfor %}
    BLT.S LR10 {{cr.k}} {{tag}}_channel ;;
    {{bias('AGG.SUM LR7 ' ~ cr.one ~ '.L', 'LR0')}}
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR6 {{cr.lanes}} {{tag}}_input_ok ;;
    SET LR6 CR0 ; INC LR11 1 ;;
{{tag}}_input_ok:
    BLT.S LR7 {{cr.lanes}} {{tag}}_output_ok ;;
    {{store(cr.full)}} ;;
    SET LR7 CR0 ;;
{{tag}}_output_ok:
    BLT.S LR8 LR14 {{tag}}_pixel ;;
{% endmacro %}
{% macro group(count, tag) %}
    SET LR7 CR0 ;;
    {% for r in range(count) %}{{ row(r, tag ~ '_' ~ r) }}{% endfor %}
    {% if (count*w)%128 %}{{store(cr.tail if count == 4 else cr.lasttail)}} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{w}} ; DEC LR3 1 ;;
channel:
    SET LR2 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{h//4}} ;;
    {% if h//4 %}
group_loop:
    {{ group(4, 'full') }}
    INC LR2 {{2*run}} ; DEC LR15 1 ;;
    BGT.S LR15 CR0 group_loop ;;
    {% endif %}
    {% if h%4 %}{{ group(h%4, 'last') }}{% endif %}
    ADD LR4 LR4 {{cr.coeffstep}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.n}} channel ;;
{% endif %}
    HALT ;;

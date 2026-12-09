{% macro output(row) %}
{% set pos = row * 128 %}
{% set item = pos // in0_d2 %}
{% set col = pos % in0_d2 %}
{% set srcrow = item * ((in0_d2 + 127)//128) + col // 128 %}
{% set offset = col % 128 %}
{% set first = [128, in0_d2-col, 128-offset]|min %}
    SET LR2 LR10 ; SET LR8 CR0 ;;
    INC LR2 {{ srcrow }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR8 {{ offset }} ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% set ns = namespace(done=first) %}
{% for segment in range(2) %}
{% if ns.done < 128 %}
{% set absolute = pos + ns.done %}
{% set nextitem = absolute // in0_d2 %}
{% set nextcol = absolute % in0_d2 %}
{% set nextrow = nextitem * ((in0_d2 + 127)//128) + nextcol // 128 %}
{% set count = [128-ns.done, in0_d2-nextcol, 128-nextcol%128]|min %}
    SET LR2 LR10 ; SET LR4 {{ cr.index_low }} ; SET LR5 {{ cr.index_high }} ;;
    SET LR6 {{ cr.index_low }} ; SET LR7 {{ cr.index_high }} ;;
    INC LR2 {{ nextrow }} ; ADDBI LRD4 {{ nextcol % 128 }} ; ADDBI LRD6 {{ ns.done }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for k in range(count//8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% set ns.done = ns.done + count %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR1 1 ;;
group:
{% for block in range(8) %}
{% for r in range((in0_d2 + 127)//128) %}
{% set row = block * ((in0_d2 + 127)//128) + r %}
{% if row < in0_d2 // 16 %}{{ output(row) }}{% endif %}
{% endfor %}
{% endfor %}
    ADD LR10 LR10 {{ cr.group_input }} ; INC LR11 1 ; BLT.S LR11 {{ cr.group_last }} group ;;
    HALT ;;

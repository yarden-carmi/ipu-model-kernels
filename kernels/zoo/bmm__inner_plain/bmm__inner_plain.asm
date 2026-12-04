{% set chunks = (k+127)//128 %}
{# LR2 selects the batch lane of each four-lane key in the RHS. LR1
   advances from column to column and stays live across heads. #}
    DEC LR5 1 ; DEC LR6 1 ;;
group:
    SET LR1 CR0 ; SET LR4 {{ cr.head_pairs }}.L ;;
head:
    SET LR14 {{ cr.indices }} ; SET LR15 {{ cr.indices }} ;;
    ADDBI LRD14 4 ;;
    SET LR12 {{ cr.indices }} ; SET LR14 {{ cr.indices }} ; ADD LR13 LR15 LR15 ;;
    ADD LR12 LR12 LR12 ; ADD LR13 LR13 LR13 ;;
    ADD LR12 LR12 LR12 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ; B first_column ;;
column:
    {% if ((k-1)//8)%4 %} ADDBI LRD12 {{ -32*(((k-1)//8)%4) }} ; {% endif %}
    {% if ((k-1)%128)//8 %} ADDBI LRD14 {{ -8*(((k-1)%128)//8) }} ; {% endif %}
    SET LR8 LR1 ; LD.MULT R0 LR1 {{ cr.vbase }} ; B extract ;;
first_column:
    SET LR8 LR1 ; LD.MULT R0 LR1 {{ cr.vbase }} ;;
extract:
{# Gather eight keys per multiply. Load the next physical RHS row on
   the last gather from the current row; store one dense row per chunk. #}
{% for c in range(chunks) %}
{% set keys = [k-c*128,128]|min %}
{% for block in range((keys+7)//8) %}
    MULT.VE LR2 CR1 0 LR0 {{ cr.emit }}.H {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD12 LRD14 0 ;
    {% if c==0 and block==0 and k>8 %} ADD LR1 LR1 {{ cr.brows }} ; {% endif %}
    {% if block %} ADDBI LRD12 {{ -96 if block%4==0 else 32 }} ; ADDBI LRD14 8 ;
    {% elif c %} ADDBI LRD12 -96 ; ADDBI LRD14 -120 ; {% endif %}
    {% if block%4 == 3 and (c+1<chunks or not loop.last) %}
      INC LR8 1 ; LD.MULT R0 LR8 {{ cr.vbase }} ;
    {% endif %}
    {% if c+1<chunks and block==14 %} INC LR7 1 ; {% endif %}
    {% if loop.last %}
      {% if c+1==chunks %} INC LR7 1 ; {% endif %} ACTIVATE.QUANTIZE identity {{ cr.dots }}.{{ 'L' if c==0 else 'H' }} {{ cr.qf_in1 }}.L {{ cr.panel }} LR7 ;
      {% if c+1==chunks %} {% if k<=8 %} ADD LR1 LR1 {{ cr.brows }} ; {% endif %} BLT.S LR7 {{ cr.panel_end }} column ; {% endif %}
    {% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR11 {{ cr.head_pairs }}.H ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR12 128 ; INC LR13 128 ; INC LR14 128 ;;
    INC LR13 128 ; INC LR14 128 ; INC LR15 {{ 2*n-2 if n>1 else 1 }} ;;
    INC LR14 128 ;;
{% macro dots(tail=false) %}
{# Two query rows stay resident in RC. Each dense RHS load feeds both
   reductions, which write directly to the two halves of the output. #}
{% for c in range(chunks) %}
    MULT.RC.VV {{ 'LR0 R0' if c==0 else 'LR12 R1' }} 0 LR0 {{ cr.dots }}.{{ 'L' if c==0 else 'H' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c==0 else '' }} LR9 {{ cr.dots }}.{{ 'L' if c==0 else 'H' }} ;
    {% if c==0 %} INC LR9 1 ; INC LR10 1 ; {% endif %} ;;
    MULT.RC.VV {{ 'LR13 R0' if c==0 else 'LR14 R1' }} 0 LR0 {{ cr.dots }}.{{ 'L' if c==0 else 'H' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c==0 else '' }} LR10 {{ cr.dots }}.{{ 'L' if c==0 else 'H' }} ;
    {% if not tail or not loop.last %} INC LR7 1 ; LD.MULT {{ 'R1' if chunks==2 and c==0 else 'R0' }} LR7 {{ cr.panel }} ; {% endif %}
    {% if loop.last %}
      {% if tail %} INC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.emit }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR11 1 ; BGT.S LR11 CR1 pair ;
      {% else %} BLT.S LR10 LR15 dot_column ; {% endif %}
    {% endif %} ;;
{% endfor %}
{% endmacro %}
pair:
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    {% if chunks==2 %} INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;; {% endif %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR13 ; DEC LR9 1 ; SET LR10 CR0 ;;
    {% if chunks==2 %} INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ;; {% endif %}
    LD.MULT R0 LR7 {{ cr.panel }} ; {{ 'INC LR10 ' ~ (n-1) if n>1 else 'DEC LR10 1' }} ;;
{% if n>1 %}
dot_column:
    {{ dots() }}
{% endif %}
    {{ dots(true) }}
    DEC LR4 1 ; BEQ LR4 CR1 next_group ;;
    B head ;;
next_group:
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;

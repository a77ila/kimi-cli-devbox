# Skills

Canonical home for AI agent skills in this repository, grouped by
context/subject:

```text
.ai/skills/
└── <category>/
    └── <skill-name>/
        └── SKILL.md
```

- `<category>` groups related skills by subject (for example
  `project-setup/`).
- `<skill-name>/SKILL.md` is a Kimi Code directory skill bundle. Keep
  supporting files inside the skill directory.
- Register the folder in Kimi Code with `extra_skill_dirs = [".ai/skills"]`
  in the project's `config.toml`.

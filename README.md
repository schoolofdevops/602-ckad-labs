# CKAD in 7 Weeks: lab files

Lab files for the course "Certified Kubernetes Application Developer (CKAD) in 7 Weeks" by School of DevOps,
part of the Kubestronaut Path. The lessons and lab pages are at https://kubestronaut.schoolofdevops.com/ckad/

## Use

```bash
git clone https://github.com/schoolofdevops/602-ckad-labs.git
cd 602-ckad-labs
```

Each lab page starts with one command, `bash labs/mN/setup.sh`, which builds a fresh practice cluster with kind on
Docker. You need Docker, kind, kubectl and helm; the Setup pages of the site list the versions and how to check them.

- `labs/mN/setup.sh` builds the starting state of the lab of day N.
- `labs/mN/answers/` holds the files a lab page asks you to compare with or apply.
- `labs/mN/task-prep.sh` and `labs/mN/check-task.sh` prepare and check the timed task at the end of a lab.

Days are added as they are released. Any password or key in these files is a made-up teaching value.

## Licence

CC BY-NC-SA 4.0. See `LICENSE`.
